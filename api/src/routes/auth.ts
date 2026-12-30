import { createHmac, randomInt, randomUUID, timingSafeEqual } from 'node:crypto';

import { Router, type RequestHandler } from 'express';
import rateLimit from 'express-rate-limit';
import jwt from 'jsonwebtoken';
import nodemailer from 'nodemailer';
import type { Pool, PoolClient } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { hashSecret, verifySecret } from '../security/secret-hash.js';
import { requireAuth, signupSubject } from '../middleware/require-auth.js';

const signupSchema = z.object({
  email: z.string().trim().email().max(254).transform((value) => value.toLowerCase()),
  phone: z.string().regex(/^237\d{9}$/, 'Phone must contain 237 followed by 9 digits.'),
  password: z.string().min(10).max(128),
  display_name: z.string().trim().min(1).max(100),
});

const verifyEmailSchema = z.object({
  email: z.string().trim().email().max(254).transform((value) => value.toLowerCase()),
  code: z.string().regex(/^\d{6}$/),
});

const setPinSchema = z.object({ pin: z.string().regex(/^\d{4}$/) });
const loginSchema = z.object({
  email: z.string().trim().email().max(254).transform((value) => value.toLowerCase()),
  password: z.string().min(1).max(128),
});

interface NewUserRow {
  id: string;
}

interface OtpRow {
  code_hash: string;
  expires_at: Date;
  attempts: number;
}

interface LoginUserRow {
  id: string;
  email: string;
  phone: string;
  handle: string;
  display_name: string | null;
  password_hash: string | null;
  email_verified: boolean;
  kyc_level: number;
}

export type VerificationEmailSender = (email: string, code: string) => Promise<void>;

const dummyPasswordHash = `scrypt$${Buffer.alloc(16).toString('base64url')}$${Buffer.alloc(64, 1).toString('base64url')}`;

function makeHandleBase(displayName: string): string {
  const normalized = displayName
    .normalize('NFKD')
    .replace(/\p{M}/gu, '')
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '-')
    .replace(/^-+|-+$/g, '');
  return normalized.slice(0, 30) || 'user';
}

async function createUniqueHandle(client: PoolClient, displayName: string): Promise<string> {
  const base = makeHandleBase(displayName);
  await client.query('SELECT pg_advisory_xact_lock(hashtext($1)::bigint)', [base]);

  for (let suffix = 0; suffix < 100_000; suffix += 1) {
    const tail = suffix === 0 ? '' : `-${suffix + 1}`;
    const candidate = `${base.slice(0, 32 - tail.length)}${tail}`;
    const exists = await client.query('SELECT 1 FROM users WHERE handle = $1', [candidate]);
    if (exists.rowCount === 0) return candidate;
  }

  throw new ApiError(503, 'HANDLE_UNAVAILABLE', 'Could not create a unique handle.');
}

function otpHash(email: string, code: string, secret: string): Buffer {
  return createHmac('sha256', secret).update(`${email}:${code}`).digest();
}

function otpMatches(email: string, code: string, storedHash: string, secret: string): boolean {
  try {
    const stored = Buffer.from(storedHash, 'hex');
    const candidate = otpHash(email, code, secret);
    return stored.length === candidate.length && timingSafeEqual(stored, candidate);
  } catch {
    return false;
  }
}

async function sendVerificationEmail(config: AppConfig, email: string, code: string): Promise<void> {
  if (!config.SMTP_HOST || !config.SMTP_FROM) {
    throw new ApiError(503, 'EMAIL_UNAVAILABLE', 'Email verification is temporarily unavailable.');
  }

  const transport = nodemailer.createTransport({
    host: config.SMTP_HOST,
    port: config.SMTP_PORT,
    secure: config.SMTP_SECURE,
    ...(config.SMTP_USER && config.SMTP_PASSWORD
      ? { auth: { user: config.SMTP_USER, pass: config.SMTP_PASSWORD } }
      : {}),
    connectionTimeout: 10_000,
    greetingTimeout: 10_000,
    socketTimeout: 10_000,
  });

  try {
    await transport.sendMail({
      from: config.SMTP_FROM,
      to: email,
      subject: 'Verify your LBPay Lite email',
      text: `Your LBPay Lite verification code is ${code}. It expires in 10 minutes.`,
    });
  } catch {
    throw new ApiError(503, 'EMAIL_UNAVAILABLE', 'Email verification is temporarily unavailable.');
  } finally {
    transport.close();
  }
}

function issueToken(userId: string, scope: 'signup' | 'access', secret: string): string {
  return jwt.sign({ scope }, secret, {
    algorithm: 'HS256',
    subject: userId,
    expiresIn: scope === 'signup' ? '30m' : '30d',
  });
}

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createAuthRouter(
  pool: Pool,
  config: AppConfig,
  sendEmail: VerificationEmailSender = (email, code) => sendVerificationEmail(config, email, code),
): Router {
  const router = Router();
  router.use(
    rateLimit({
      windowMs: 60_000,
      limit: 10,
      standardHeaders: 'draft-8',
      legacyHeaders: false,
      handler: (_request, response) => {
        response.status(429).json({
          error: { code: 'RATE_LIMITED', message: 'Too many requests.' },
        });
      },
    }),
  );

  router.post(
    '/signup',
    asyncHandler(async (request, response) => {
      const input = signupSchema.parse(request.body);
      const passwordHash = await hashSecret(input.password);
      const code = randomInt(0, 1_000_000).toString().padStart(6, '0');
      const codeHash = otpHash(input.email, code, config.JWT_SECRET).toString('hex');
      const client = await pool.connect();

      try {
        await client.query('BEGIN');
        const userId = randomUUID();
        const handle = await createUniqueHandle(client, input.display_name);
        await client.query<NewUserRow>(
          `INSERT INTO users (id, email, phone, handle, display_name, password_hash)
           VALUES ($1, $2, $3, $4, $5, $6)
           RETURNING id`,
          [userId, input.email, input.phone, handle, input.display_name, passwordHash],
        );
        await client.query(
          `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
           VALUES ($1, $2, 'wallet', 0)`,
          [randomUUID(), userId],
        );
        await client.query(
          `INSERT INTO otp_codes (email, code_hash, expires_at, attempts)
           VALUES ($1, $2, now() + interval '10 minutes', 0)`,
          [input.email, codeHash],
        );

        await sendEmail(input.email, code);
        await client.query('COMMIT');
        response.status(201).json({ signup_token: issueToken(userId, 'signup', config.JWT_SECRET) });
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        if (error && typeof error === 'object' && 'code' in error && error.code === '23505') {
          throw new ApiError(409, 'ACCOUNT_ALREADY_EXISTS', 'An account already uses this email or phone.');
        }
        throw error;
      } finally {
        client.release();
      }
    }),
  );

  router.post(
    '/verify-email',
    asyncHandler(async (request, response) => {
      const input = verifyEmailSchema.parse(request.body);
      const client = await pool.connect();
      let verified = false;

      try {
        await client.query('BEGIN');
        const result = await client.query<OtpRow>(
          `SELECT code_hash, expires_at, attempts
             FROM otp_codes
            WHERE email = $1
            FOR UPDATE`,
          [input.email],
        );
        const otp = result.rows[0];
        if (otp && otp.attempts < 5 && otp.expires_at.getTime() > Date.now()) {
          if (otpMatches(input.email, input.code, otp.code_hash, config.JWT_SECRET)) {
            await client.query('UPDATE users SET email_verified = true WHERE email = $1', [input.email]);
            await client.query('DELETE FROM otp_codes WHERE email = $1', [input.email]);
            verified = true;
          } else {
            await client.query('UPDATE otp_codes SET attempts = attempts + 1 WHERE email = $1', [input.email]);
          }
        }
        await client.query('COMMIT');
      } catch (error) {
        await client.query('ROLLBACK').catch(() => undefined);
        throw error;
      } finally {
        client.release();
      }

      if (!verified) throw new ApiError(400, 'OTP_INVALID', 'Verification code is invalid or expired.');
      response.json({ verified: true });
    }),
  );

  router.post(
    '/set-pin',
    requireAuth(config, 'signup'),
    asyncHandler(async (request, response) => {
      const { pin } = setPinSchema.parse(request.body);
      const userId = signupSubject(request);
      const pinHash = await hashSecret(pin);
      const result = await pool.query(
        `UPDATE users
            SET pin_hash = $2, pin_failed_count = 0, pin_locked_until = NULL
          WHERE id = $1 AND email_verified = true
          RETURNING id`,
        [userId, pinHash],
      );
      if (result.rowCount === 0) {
        throw new ApiError(403, 'EMAIL_NOT_VERIFIED', 'Verify your email before setting a PIN.');
      }
      response.json({ pin_set: true });
    }),
  );

  router.post(
    '/login',
    asyncHandler(async (request, response) => {
      const input = loginSchema.parse(request.body);
      const result = await pool.query<LoginUserRow>(
        `SELECT id, email, phone, handle, display_name, password_hash, email_verified, kyc_level
           FROM users
          WHERE email = $1`,
        [input.email],
      );
      const user = result.rows[0];
      const passwordValid = await verifySecret(input.password, user?.password_hash ?? dummyPasswordHash);
      if (!user || !passwordValid || !user.email_verified) {
        throw new ApiError(401, 'LOGIN_FAILED', 'Email or password is incorrect.');
      }

      response.json({
        token: issueToken(user.id, 'access', config.JWT_SECRET),
        user: {
          id: user.id,
          email: user.email,
          phone: user.phone,
          handle: user.handle,
          display_name: user.display_name,
          kyc_level: user.kyc_level,
        },
      });
    }),
  );

  return router;
}

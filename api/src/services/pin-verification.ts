import type { Request } from 'express';
import type { Pool } from 'pg';

import { ApiError } from '../errors.js';
import { verifyPin } from '../security/pin-hash.js';
import { accessSubject } from '../middleware/require-auth.js';

interface PinAccountRow {
  pin_hash: string | null;
  pin_failed_count: number;
  pin_locked_until: Date | null;
}

function pinFailure(remainingSeconds: number): ApiError {
  return new ApiError(
    401,
    'PIN_VERIFICATION_FAILED',
    'PIN could not be verified.',
    { remaining_seconds: remainingSeconds },
  );
}

export function pinLockSeconds(failedCount: number): number | null {
  if (failedCount < 4 || (failedCount - 4) % 4 !== 0) return null;
  return Math.min(60 * 2 ** Math.floor((failedCount - 4) / 4), 15 * 60);
}

export function createRequirePin(pool: Pool): (request: Request) => Promise<void> {
  async function requirePin(request: Request): Promise<void> {
    const userId = accessSubject(request);
    const pin = request.body?.pin;
    const client = await pool.connect();
    let failure: ApiError | undefined;

    try {
      await client.query('BEGIN');
      const result = await client.query<PinAccountRow>(
        `SELECT pin_hash, pin_failed_count, pin_locked_until
           FROM users
          WHERE id = $1
          FOR UPDATE`,
        [userId],
      );
      const user = result.rows[0];

      if (!user) {
        failure = new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
      } else if (!user.pin_hash) {
        failure = new ApiError(403, 'PIN_NOT_SET', 'Set a PIN before making a payment.');
      } else if (user.pin_locked_until && user.pin_locked_until.getTime() > Date.now()) {
        failure = pinFailure(Math.ceil((user.pin_locked_until.getTime() - Date.now()) / 1000));
      } else if (typeof pin === 'string' && await verifyPin(pin, user.pin_hash)) {
        await client.query(
          'UPDATE users SET pin_failed_count = 0, pin_locked_until = NULL WHERE id = $1',
          [userId],
        );
      } else {
        const failedCount = user.pin_failed_count + 1;
        let lockedUntil: Date | null = null;
        let remainingSeconds = 0;
        const lockSeconds = pinLockSeconds(failedCount);
        if (lockSeconds !== null) {
          lockedUntil = new Date(Date.now() + lockSeconds * 1000);
          remainingSeconds = lockSeconds;
        }
        await client.query(
          'UPDATE users SET pin_failed_count = $2, pin_locked_until = $3 WHERE id = $1',
          [userId, failedCount, lockedUntil],
        );
        failure = pinFailure(remainingSeconds);
      }

      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }

    if (failure) throw failure;
  }

  return requirePin;
}

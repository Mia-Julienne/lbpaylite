import 'dotenv/config';

import { randomBytes, randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { createServer } from 'node:http';

import express from 'express';
import { Pool, type PoolClient } from 'pg';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test, vi } from 'vitest';

import { LedgerError, postEntries } from './post-entries.js';
import { auditLedger } from '../audit.js';
import { loadConfig } from '../config.js';
import { createAuthRouter } from '../routes/auth.js';
import { createPinRouter } from '../routes/pin.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;

test('unbalanced ledger entries are rejected before database work', async () => {
  const query = vi.fn();
  const client = { query } as unknown as PoolClient;

  await expect(
    postEntries(client, randomUUID(), [
      { accountId: randomUUID(), amountXaf: -100n },
      { accountId: randomUUID(), amountXaf: 99n },
    ]),
  ).rejects.toMatchObject({ code: 'UNBALANCED_ENTRIES' });
  expect(query).not.toHaveBeenCalled();
});

describe.skipIf(!testDatabaseUrl)('PostgreSQL ledger integration', () => {
  let adminPool: Pool;
  let testPool: Pool | undefined;
  let schemaName = '';
  let walletId = '';
  let suspenseId = '';

  beforeAll(async () => {
    schemaName = `lbpay_test_${randomUUID().replaceAll('-', '')}`;
    adminPool = new Pool({ connectionString: testDatabaseUrl });
    await adminPool.query(`CREATE SCHEMA "${schemaName}"`);
    testPool = new Pool({
      connectionString: testDatabaseUrl,
      options: `-c search_path=${schemaName}`,
    });
    for (const migrationName of ['001_core.sql', '002_deposits.sql', '002_savings.sql', '003_transfers.sql', '004_sync.sql', '005_query_indexes.sql']) {
      await testPool.query(await readFile(join(process.cwd(), 'migrations', migrationName), 'utf8'));
    }
  });

  afterAll(async () => {
    if (testPool) expect(await auditLedger(testPool, () => undefined)).toBe(true);
    await testPool?.end();
    if (schemaName) await adminPool?.query(`DROP SCHEMA "${schemaName}" CASCADE`);
    await adminPool?.end();
  });

  afterEach(async () => {
    if (testPool) expect(await auditLedger(testPool, () => undefined)).toBe(true);
  });

  beforeEach(async () => {
    await testPool!.query('TRUNCATE ledger_entries, transactions, accounts, users CASCADE');
    const userId = randomUUID();
    await testPool!.query(
      `INSERT INTO users (id, phone, handle) VALUES ($1, '237612345678', 'ledger-test')`,
      [userId],
    );
    walletId = randomUUID();
    suspenseId = randomUUID();
    await testPool!.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
       VALUES ($1, $3, 'wallet', 100), ($2, NULL, 'suspense', 0)`,
      [walletId, suspenseId, userId],
    );
  });

  async function addTransaction(amountXaf: bigint): Promise<string> {
    const id = randomUUID();
    const user = await testPool!.query<{ id: string }>(
      `SELECT owner_user_id AS id FROM accounts WHERE id = $1`,
      [walletId],
    );
    await testPool!.query(
      `INSERT INTO transactions (id, reference, user_id, kind, amount_xaf)
       VALUES ($1, $2, $3, 'wallet_transfer', $4)`,
      [
        id,
        `TXN_${randomBytes(8).toString('hex').slice(0, 10)}`,
        user.rows[0]!.id,
        amountXaf.toString(),
      ],
    );
    return id;
  }

  async function attemptDebit(transactionId: string): Promise<boolean> {
    const client = await testPool!.connect();
    try {
      await client.query('BEGIN');
      await postEntries(client, transactionId, [
        { accountId: walletId, amountXaf: -75n },
        { accountId: suspenseId, amountXaf: 75n },
      ]);
      await client.query('COMMIT');
      return true;
    } catch (error) {
      await client.query('ROLLBACK');
      if (error instanceof LedgerError && error.code === 'INSUFFICIENT_FUNDS') return false;
      throw error;
    } finally {
      client.release();
    }
  }

  test('two concurrent wallet debits allow exactly one when only one can be funded', async () => {
    const transactions = await Promise.all([addTransaction(75n), addTransaction(75n)]);
    const results = await Promise.all(transactions.map(attemptDebit));

    expect(results.filter(Boolean)).toHaveLength(1);
    const wallet = await testPool!.query<{ balance_xaf: string }>(
      'SELECT balance_xaf::text FROM accounts WHERE id = $1',
      [walletId],
    );
    expect(BigInt(wallet.rows[0]!.balance_xaf)).toBe(25n);
  });

  test('the sum of all ledger entries remains zero', async () => {
    const transactionId = await addTransaction(75n);
    expect(await attemptDebit(transactionId)).toBe(true);

    const result = await testPool!.query<{ total: string }>(
      'SELECT COALESCE(SUM(amount_xaf), 0)::text AS total FROM ledger_entries',
    );
    expect(BigInt(result.rows[0]!.total)).toBe(0n);
  });

  test('signup, email verification, PIN setup, login, and four-failure lockout work', async () => {
    const config = loadConfig({
      DATABASE_URL: testDatabaseUrl!,
      JWT_SECRET: 'ledger-auth-test-secret-32-characters-long',
      PORT: '3000',
      RAIL: 'fake',
    });
    let deliveredCode = '';
    const app = express();
    app.use(express.json());
    app.use(
      '/v1/auth',
      createAuthRouter(testPool!, config, async (_email, code) => {
        deliveredCode = code;
      }),
    );
    app.use('/v1/pin', createPinRouter(testPool!, config));
    const server = createServer(app);
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('Test server did not bind a TCP port.');
    const baseUrl = `http://127.0.0.1:${address.port}`;

    try {
      const signupResponse = await fetch(`${baseUrl}/v1/auth/signup`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({
          email: 'amina@example.test',
          phone: '237699887766',
          password: 'correct-horse-42',
          display_name: 'Amina Njoya',
        }),
      });
      expect(signupResponse.status).toBe(201);
      const signup = (await signupResponse.json()) as { signup_token: string };
      expect(signup.signup_token).toBeTruthy();
      expect(deliveredCode).toMatch(/^\d{6}$/);

      const verifyResponse = await fetch(`${baseUrl}/v1/auth/verify-email`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ email: 'amina@example.test', code: deliveredCode }),
      });
      expect(verifyResponse.status).toBe(200);

      const setPinResponse = await fetch(`${baseUrl}/v1/auth/set-pin`, {
        method: 'POST',
        headers: {
          authorization: `Bearer ${signup.signup_token}`,
          'content-type': 'application/json',
        },
        body: JSON.stringify({ pin: '1234' }),
      });
      expect(setPinResponse.status).toBe(200);

      const loginResponse = await fetch(`${baseUrl}/v1/auth/login`, {
        method: 'POST',
        headers: { 'content-type': 'application/json' },
        body: JSON.stringify({ email: 'amina@example.test', password: 'correct-horse-42' }),
      });
      expect(loginResponse.status).toBe(200);
      const login = (await loginResponse.json()) as {
        token: string;
        user: { handle: string; kyc_level: number };
      };
      expect(login.token).toBeTruthy();
      expect(login.user.handle).toBe('amina-njoya');
      expect(login.user.kyc_level).toBe(0);

      for (let attempt = 0; attempt < 4; attempt += 1) {
        const pinResponse = await fetch(`${baseUrl}/v1/pin/verify`, {
          method: 'POST',
          headers: {
            authorization: `Bearer ${login.token}`,
            'content-type': 'application/json',
          },
          body: JSON.stringify({ pin: '9999' }),
        });
        expect(pinResponse.status).toBe(401);
        const pinError = (await pinResponse.json()) as {
          error: { code: string; message: string; details: { remaining_seconds: number } };
        };
        expect(pinError.error.code).toBe('PIN_VERIFICATION_FAILED');
        expect(pinError.error.message).toBe('PIN could not be verified.');
        if (attempt === 3) expect(pinError.error.details.remaining_seconds).toBe(60);
      }

      const wallet = await testPool!.query(
        `SELECT a.kind, a.balance_xaf::text AS balance_xaf
           FROM accounts a JOIN users u ON u.id = a.owner_user_id
          WHERE u.email = 'amina@example.test'`,
      );
      expect(wallet.rows).toEqual([{ kind: 'wallet', balance_xaf: '0' }]);
    } finally {
      await new Promise<void>((resolve, reject) => {
        server.close((error) => (error ? reject(error) : resolve()));
      });
    }
  });
});


import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { once } from 'node:events';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { createServer, type Server } from 'node:http';

import express from 'express';
import jwt from 'jsonwebtoken';
import pino from 'pino';
import { Pool } from 'pg';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test } from 'vitest';

import { createApp } from '../app.js';
import { auditLedger } from '../audit.js';
import { loadConfig } from '../config.js';
import { postEntries } from '../ledger/post-entries.js';
import { FakeRail } from '../rails/FakeRail.js';
import { hashPin } from '../security/pin-hash.js';
import { hashSecret } from '../security/secret-hash.js';
import { prepareTransfer, type TransferInput } from '../services/transfers.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const jwtSecret = 'money-integration-test-secret-at-least-32-chars';
const migrations = [
  '001_core.sql', '002_deposits.sql', '002_savings.sql', '003_transfers.sql',
  '004_sync.sql', '005_query_indexes.sql',
];

interface ApiResult {
  status: number;
  body: Record<string, any>;
}

describe.skipIf(!testDatabaseUrl)('money system HTTP integration', () => {
  let adminPool: Pool;
  let pool: Pool;
  let schemaName = '';
  let server: Server;
  let baseUrl: string;
  let rail: FakeRail;
  let actorId = '';
  let actorPhone = '';
  let actorWalletId = '';
  let receiverId = '';
  let receiverPhone = '';
  let receiverWalletId = '';
  let token = '';
  let passwordHash = '';
  let pinHash = '';
  let accountIds: Record<string, string>;

  beforeAll(async () => {
    schemaName = `lbpay_money_${randomUUID().replaceAll('-', '')}`;
    adminPool = new Pool({ connectionString: testDatabaseUrl });
    await adminPool.query(`CREATE SCHEMA "${schemaName}"`);
    pool = new Pool({ connectionString: testDatabaseUrl, options: `-c search_path=${schemaName}` });
    for (const migrationName of migrations) {
      await pool.query(await readFile(join(process.cwd(), 'migrations', migrationName), 'utf8'));
    }

    passwordHash = await hashSecret('integration-password-42');
    pinHash = await hashPin('1234');
    rail = new FakeRail();
    const config = loadConfig({
      DATABASE_URL: testDatabaseUrl!,
      JWT_SECRET: jwtSecret,
      PORT: '3000',
      RAIL: 'fake',
    });
    const app = createApp({ pool, config, logger: pino({ enabled: false }), rail });
    server = createServer(app);
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('Test server did not bind a TCP port.');
    baseUrl = `http://127.0.0.1:${address.port}`;
  });

  afterAll(async () => {
    await new Promise<void>((resolve, reject) => {
      if (!server?.listening) return resolve();
      server.close((error) => (error ? reject(error) : resolve()));
    });
    await pool?.end();
    if (schemaName) await adminPool?.query(`DROP SCHEMA IF EXISTS "${schemaName}" CASCADE`);
    await adminPool?.end();
  });

  beforeEach(async () => {
    await pool.query('TRUNCATE webhook_events, sync_ops, pay_links, pot_events, savings_pots, ledger_entries, transactions, accounts, users CASCADE');
    actorId = randomUUID();
    receiverId = randomUUID();
    actorPhone = `23767${randomUUID().replaceAll('-', '').slice(0, 7)}`;
    receiverPhone = `23768${randomUUID().replaceAll('-', '').slice(0, 7)}`;
    actorWalletId = randomUUID();
    receiverWalletId = randomUUID();
    accountIds = {
      suspense: randomUUID(), fee_revenue: randomUUID(), penalty_revenue: randomUUID(),
      float_mtn: randomUUID(), float_orange: randomUUID(),
    };
    await pool.query(
      `INSERT INTO users (id, email, phone, handle, display_name, password_hash, pin_hash, email_verified)
       VALUES ($1, $3, $4, 'sender', 'Sender', $5, $6, true),
              ($2, $7, $8, 'receiver', 'Receiver', $5, $6, true)`,
      [actorId, receiverId, `sender-${actorId}@example.test`, actorPhone, passwordHash, pinHash,
        `receiver-${receiverId}@example.test`, receiverPhone],
    );
    await pool.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf) VALUES
       ($1, $6, 'wallet', 0), ($2, $7, 'wallet', 0),
       ($3, NULL, 'suspense', 0), ($4, NULL, 'fee_revenue', 0),
       ($5, NULL, 'penalty_revenue', 0), ($8, NULL, 'float_mtn', 0), ($9, NULL, 'float_orange', 0)`,
      [actorWalletId, receiverWalletId, accountIds.suspense, accountIds.fee_revenue,
        accountIds.penalty_revenue, actorId, receiverId, accountIds.float_mtn, accountIds.float_orange],
    );
    token = jwt.sign({ scope: 'access' }, jwtSecret, { algorithm: 'HS256', subject: actorId, expiresIn: '30d' });
    await fundWallet(100_000n);
  });

  afterEach(async () => {
    expect(await auditLedger(pool, () => undefined), 'ledger audit must pass after every integration test').toBe(true);
  });

  async function request(path: string, init: RequestInit = {}): Promise<ApiResult> {
    const headers = new Headers(init.headers);
    headers.set('authorization', `Bearer ${token}`);
    if (init.body && !headers.has('content-type')) headers.set('content-type', 'application/json');
    const response = await fetch(`${baseUrl}${path}`, { ...init, headers });
    const body = await response.json() as Record<string, any>;
    return { status: response.status, body };
  }

  function post(path: string, body: unknown, key = randomUUID()): Promise<ApiResult> {
    return request(path, {
      method: 'POST',
      headers: { 'Idempotency-Key': key },
      body: JSON.stringify(body),
    });
  }

  async function fundWallet(amountXaf: bigint): Promise<void> {
    const transactionId = randomUUID();
    await pool.query(
      `INSERT INTO transactions (id, reference, user_id, kind, status, step, amount_xaf)
       VALUES ($1, $2, $3, 'deposit', 'success', 'completed', $4::bigint)`,
      [transactionId, `TXN_${randomUUID().replaceAll('-', '').slice(0, 10)}`, actorId, amountXaf.toString()],
    );
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      await postEntries(client, transactionId, [
        { accountId: accountIds.float_mtn, amountXaf: -amountXaf },
        { accountId: actorWalletId, amountXaf },
      ]);
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }
  }

  async function balance(accountId: string): Promise<bigint> {
    const result = await pool.query<{ balance_xaf: string }>(
      'SELECT balance_xaf::text FROM accounts WHERE id = $1', [accountId],
    );
    return BigInt(result.rows[0]!.balance_xaf);
  }

  async function settled(id: string): Promise<void> {
    for (let attempt = 0; attempt < 30; attempt += 1) {
      const result = await pool.query<{ status: string }>('SELECT status FROM transactions WHERE id = $1', [id]);
      if (result.rows[0]?.status !== 'pending') return;
      await new Promise((resolve) => setTimeout(resolve, 10));
    }
    throw new Error(`Transaction ${id} did not settle in time.`);
  }

  async function sendWebhook(railReference: string, status: 'success' | 'failed'): Promise<void> {
    const webhook = rail.simulateWebhook(railReference, status).body as Record<string, unknown>;
    await request('/v1/webhooks/campay', {
      method: 'POST',
      body: JSON.stringify({ ...webhook, amount: String(webhook.amount) }),
    });
  }

  test('deposit endpoint settles success and duplicate webhooks only once', async () => {
    const key = randomUUID();
    const result = await post('/v1/deposits', { amount: 10_000, phone: actorPhone, network: 'mtn' }, key);
    expect(result.status).toBe(202);
    const id = result.body.id as string;
    const reference = result.body.reference as string;
    const railReference = rail.findReference(reference)!;
    expect(railReference).toBeTruthy();

    await Promise.all([sendWebhook(railReference, 'success'), sendWebhook(railReference, 'success'), sendWebhook(railReference, 'success')]);
    await settled(id);
    expect(await balance(actorWalletId)).toBe(109_840n);
    expect((await pool.query('SELECT id FROM ledger_entries WHERE transaction_id = $1', [id])).rows).toHaveLength(3);
  });

  test('deposit endpoint records a failed collection without crediting the wallet', async () => {
    const result = await post('/v1/deposits', { amount: 10_013, phone: actorPhone, network: 'mtn' });
    expect(result.status).toBe(202);
    const railReference = rail.findReference(result.body.reference as string)!;
    await sendWebhook(railReference, 'failed');
    await settled(result.body.id as string);
    const transaction = await pool.query<{ status: string; error_code: string }>(
      'SELECT status, error_code FROM transactions WHERE id = $1', [result.body.id],
    );
    expect(transaction.rows[0]).toMatchObject({ status: 'failed', error_code: 'RAIL_FAILED' });
    expect(await balance(actorWalletId)).toBe(100_000n);
  });

  test('deposit retries with the same idempotency key do not collect twice', async () => {
    const key = randomUUID();
    const body = { amount: 10_000, phone: actorPhone };
    const first = await post('/v1/deposits', body, key);
    const retry = await post('/v1/deposits', body, key);
    expect(first.body.id).toBe(retry.body.id);
    expect((await pool.query("SELECT id FROM transactions WHERE kind = 'deposit'")).rows).toHaveLength(1);
  });

  test('wallet transfer retries debit once; external payout failure refunds once', async () => {
    const walletKey = randomUUID();
    const walletBody = { to: '@receiver', amount: 1_000, pin: '1234', payWith: 'wallet' };
    const first = await post('/v1/transfers', walletBody, walletKey);
    const retry = await post('/v1/transfers', walletBody, walletKey);
    expect(first.body.id).toBe(retry.body.id);
    expect(await balance(actorWalletId)).toBe(99_000n);
    expect(await balance(receiverWalletId)).toBe(1_000n);

    const payoutKey = randomUUID();
    const payoutBody = { to: '237677777777', amount: 1_013, pin: '1234', payWith: 'wallet' };
    const failed = await post('/v1/transfers', payoutBody, payoutKey);
    const failedRetry = await post('/v1/transfers', payoutBody, payoutKey);
    expect(failed.body.id).toBe(failedRetry.body.id);
    expect(failed.body.status).toBe('failed');
    expect((await pool.query("SELECT id FROM transactions WHERE kind = 'refund'")).rows).toHaveLength(1);
    expect(await balance(actorWalletId)).toBe(99_000n);
  });

  test('wallet payout timeout remains pending and GET transaction reconciliation settles it', async () => {
    rail.simulateTimeoutOnce('payout');
    const result = await post('/v1/transfers', {
      to: '237677777777', amount: 1_000, pin: '1234', payWith: 'wallet',
    });
    expect(result.status).toBe(202);
    const polled = await request(`/v1/transactions/${result.body.id}`);
    expect(polled.body.status).toBe('success');
    expect(await balance(accountIds.suspense)).toBe(0n);
  });

  test('withdrawal endpoint accepts idempotent retry and pays only once', async () => {
    const key = randomUUID();
    const body = { amount: 1_000, phone: '237677777777', network: 'mtn', pin: '1234' };
    const first = await post('/v1/withdrawals', body, key);
    const retry = await post('/v1/withdrawals', body, key);
    expect(first.body.id).toBe(retry.body.id);
    expect(first.body.kind).toBe('withdrawal');
    expect(await balance(actorWalletId)).toBe(98_975n);
    expect(await balance(accountIds.float_mtn)).toBe(-99_000n);

    const failedKey = randomUUID();
    const failedBody = { amount: 1_013, phone: '237677777777', network: 'mtn', pin: '1234' };
    const failed = await post('/v1/withdrawals', failedBody, failedKey);
    const failedRetry = await post('/v1/withdrawals', failedBody, failedKey);
    expect(failed.body.id).toBe(failedRetry.body.id);
    expect(failed.body.status).toBe('failed');
    expect((await pool.query("SELECT id FROM transactions WHERE kind = 'refund'")).rows).toHaveLength(1);
    expect(await balance(actorWalletId)).toBe(98_975n);
  });

  test('every money endpoint rejects a missing idempotency key', async () => {
    const created = await request('/v1/pots', {
      method: 'POST',
      body: JSON.stringify({ name: 'Key check', goal_xaf: 10_000, rhythm: 'daily', amount_xaf: 1_000, penalty_pct: 5 }),
    });
    const potId = created.body.id as string;
    const calls = await Promise.all([
      request('/v1/deposits', { method: 'POST', body: JSON.stringify({ amount: 1_000, phone: actorPhone }) }),
      request('/v1/transfers', { method: 'POST', body: JSON.stringify({ to: '@receiver', amount: 1_000, pin: '1234', payWith: 'wallet' }) }),
      request('/v1/withdrawals', { method: 'POST', body: JSON.stringify({ amount: 1_000, phone: '237677777777', network: 'mtn', pin: '1234' }) }),
      request(`/v1/pots/${potId}/deposit`, { method: 'POST', body: JSON.stringify({ amount: 1_000, pin: '1234' }) }),
      request(`/v1/pots/${potId}/collect`, { method: 'POST', body: JSON.stringify({ pin: '1234' }) }),
      request(`/v1/pots/${potId}/quit`, { method: 'POST', body: JSON.stringify({ pin: '1234' }) }),
    ]);
    expect(calls.map((result) => result.body.error?.code)).toEqual(Array(6).fill('IDEMPOTENCY_KEY_REQUIRED'));
  });

  test('savings deposit, collect, and quit retries are idempotent', async () => {
    const created = await request('/v1/pots', {
      method: 'POST',
      body: JSON.stringify({ name: 'Trip', goal_xaf: 3_000, rhythm: 'daily', amount_xaf: 1_000, penalty_pct: 10 }),
    });
    expect(created.status).toBe(201);
    const potId = created.body.id as string;
    const depositKey = randomUUID();
    const depositBody = { amount: 3_000, pin: '1234' };
    const deposit = await post(`/v1/pots/${potId}/deposit`, depositBody, depositKey);
    const depositRetry = await post(`/v1/pots/${potId}/deposit`, depositBody, depositKey);
    expect(deposit.body.transaction.id).toBe(depositRetry.body.transaction.id);
    expect(deposit.body.pot.status).toBe('completed');

    const collectKey = randomUUID();
    const collect = await post(`/v1/pots/${potId}/collect`, { pin: '1234' }, collectKey);
    const collectRetry = await post(`/v1/pots/${potId}/collect`, { pin: '1234' }, collectKey);
    expect(collect.body.transaction.id).toBe(collectRetry.body.transaction.id);
    expect(await balance(actorWalletId)).toBe(100_000n);
    expect((await pool.query("SELECT id FROM transactions WHERE kind = 'pot_collect'")).rows).toHaveLength(1);

    const secondPot = await request('/v1/pots', {
      method: 'POST',
      body: JSON.stringify({ name: 'Emergency', goal_xaf: 10_000, rhythm: 'weekly', amount_xaf: 1_000, penalty_pct: 5 }),
    });
    const secondPotId = secondPot.body.id as string;
    await post(`/v1/pots/${secondPotId}/deposit`, { amount: 5_000, pin: '1234' });
    const preview = await request(`/v1/pots/${secondPotId}/quit-preview`);
    const quitKey = randomUUID();
    const quit = await post(`/v1/pots/${secondPotId}/quit`, { pin: '1234' }, quitKey);
    const quitRetry = await post(`/v1/pots/${secondPotId}/quit`, { pin: '1234' }, quitKey);
    expect(quit.body.transaction.id).toBe(quitRetry.body.transaction.id);
    expect(quit.body.transaction.fee_xaf).toBe(preview.body.costXaf);
    expect((await pool.query("SELECT id FROM transactions WHERE kind = 'pot_quit'")).rows).toHaveLength(1);
  });

  test('fifty parallel transfers on one wallet never overdraw it', async () => {
    const transferInputs: TransferInput[] = Array.from({ length: 50 }, () => ({
      userId: actorId,
      idempotencyKey: randomUUID(),
      to: '237677777777',
      recipientPhone: '237677777777',
      recipientNetwork: 'mtn',
      amountXaf: 2_500n,
      payWith: 'wallet',
    }));
    const results = await Promise.allSettled(transferInputs.map((input) => prepareTransfer(pool, input)));
    const succeeded = results.filter((result) => result.status === 'fulfilled');
    const failed = results.filter((result) => result.status === 'rejected');
    expect(succeeded.length).toBeGreaterThan(0);
    expect(failed.length).toBeGreaterThan(0);
    expect(await balance(actorWalletId)).toBeGreaterThanOrEqual(0n);
    expect(await balance(accountIds.suspense)).toBe(100_000n - await balance(actorWalletId));
  });
});

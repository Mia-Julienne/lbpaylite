import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

import { Pool } from 'pg';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test } from 'vitest';

import { auditLedger } from '../audit.js';
import { getSyncChanges, processSyncOps, validateSyncOps } from './sync.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const userId = '00000000-0000-4000-8000-000000000061';
const walletId = '00000000-0000-4000-8000-000000000062';

test('financial operations in sync are rejected as ONLINE_ONLY', () => {
  let caught: unknown;
  try {
    validateSyncOps([{ kind: 'pot_deposit' }]);
  } catch (error) {
    caught = error;
  }
  expect(caught).toMatchObject({ code: 'ONLINE_ONLY' });
});

test('set_pot_autosave is not an offline-queueable operation', () => {
  let caught: unknown;
  try {
    validateSyncOps([{ kind: 'set_pot_autosave' }]);
  } catch (error) {
    caught = error;
  }
  expect(caught).toMatchObject({ code: 'OP_NOT_SUPPORTED' });
});

describe.skipIf(!testDatabaseUrl)('retry-safe sync and cursors', () => {
  let adminPool: Pool;
  let pool: Pool;
  let schemaName = '';

  beforeAll(async () => {
    schemaName = `lbpay_sync_test_${randomUUID().replaceAll('-', '')}`;
    adminPool = new Pool({ connectionString: testDatabaseUrl });
    await adminPool.query(`CREATE SCHEMA "${schemaName}"`);
    pool = new Pool({ connectionString: testDatabaseUrl, options: `-c search_path=${schemaName}` });
    for (const migrationName of ['001_core.sql', '002_deposits.sql', '002_savings.sql', '003_transfers.sql', '004_sync.sql', '005_query_indexes.sql']) {
      await pool.query(await readFile(join(process.cwd(), 'migrations', migrationName), 'utf8'));
    }
  });

  afterAll(async () => {
    if (pool) expect(await auditLedger(pool, () => undefined)).toBe(true);
    await pool?.end();
    if (schemaName) await adminPool?.query(`DROP SCHEMA "${schemaName}" CASCADE`);
    await adminPool?.end();
  });

  afterEach(async () => {
    if (pool) expect(await auditLedger(pool, () => undefined)).toBe(true);
  });

  beforeEach(async () => {
    await pool.query('TRUNCATE sync_ops, pay_links, pot_events, savings_pots, ledger_entries, transactions, accounts, users CASCADE');
    await pool.query(`INSERT INTO users (id, phone, handle) VALUES ($1, '237670000061', 'sync-test')`, [userId]);
    await pool.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf) VALUES ($1, $2, 'wallet', 0)`,
      [walletId, userId],
    );
  });

  test('retrying create_pay_link creates one link and returns the stored result', async () => {
    const op = validateSyncOps([{ client_op_id: randomUUID(), kind: 'create_pay_link', payload: { title: 'Lunch' } }]);
    const first = await processSyncOps(pool, userId, op);
    const retry = await processSyncOps(pool, userId, op);
    expect(retry).toEqual(first);
    expect((await pool.query('SELECT id FROM pay_links WHERE user_id = $1', [userId])).rows).toHaveLength(1);
    expect((await pool.query('SELECT client_op_id FROM sync_ops WHERE user_id = $1', [userId])).rows).toHaveLength(1);
  });

  test('cursor returns only rows with newer global server sequences', async () => {
    const firstOp = validateSyncOps([{ client_op_id: randomUUID(), kind: 'create_pay_link', payload: { title: 'First' } }]);
    await processSyncOps(pool, userId, firstOp);
    const firstPage = await getSyncChanges(pool, userId, 0n);
    expect(firstPage.changes.balance).toHaveLength(1);
    expect(firstPage.changes.pay_links.map((row) => row.title)).toEqual(['First']);

    const secondOp = validateSyncOps([{ client_op_id: randomUUID(), kind: 'create_pay_link', payload: { title: 'Second' } }]);
    await processSyncOps(pool, userId, secondOp);
    const nextPage = await getSyncChanges(pool, userId, BigInt(firstPage.cursor));
    expect(nextPage.changes.balance).toHaveLength(0);
    expect(nextPage.changes.pay_links.map((row) => row.title)).toEqual(['Second']);
    expect(nextPage.changes.transactions).toHaveLength(0);
    expect(BigInt(nextPage.cursor)).toBeGreaterThan(BigInt(firstPage.cursor));
  });
});

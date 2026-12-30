import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

import pino from 'pino';
import { Pool } from 'pg';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test } from 'vitest';

import { auditLedger } from '../audit.js';
import { collectPot, createPot, depositIntoPot, getPot, getPotEvents, quitCostPreview, quitPot, runSavingsScheduler, type PotRow } from './savings.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;
const userId = '00000000-0000-4000-8000-000000000041';
const walletId = '00000000-0000-4000-8000-000000000042';
const suspenseId = '00000000-0000-4000-8000-000000000043';
const penaltyRevenueId = '00000000-0000-4000-8000-000000000044';
const silentLogger = pino({ enabled: false });

test('early quit cost rounds up and falls to 2% near the goal', async () => {
  const { calculateQuitCost } = await import('./savings.js');
  expect(calculateQuitCost(0n, 100_000n)).toBe(0n);
  expect(calculateQuitCost(100_000n, 100_000n)).toBe(2_000n);
  expect(calculateQuitCost(1n, 100_000n)).toBe(1n);
});

describe.skipIf(!testDatabaseUrl)('savings pot ledger flows', () => {
  let adminPool: Pool;
  let pool: Pool;
  let schemaName = '';

  beforeAll(async () => {
    schemaName = `lbpay_savings_test_${randomUUID().replaceAll('-', '')}`;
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
    await pool.query('TRUNCATE pot_events, savings_pots, ledger_entries, transactions, accounts, users CASCADE');
    await pool.query(
      `INSERT INTO users (id, phone, handle) VALUES ($1, '237670000041', 'savings-test')`,
      [userId],
    );
    await pool.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf) VALUES
       ($1, $4, 'wallet', 0), ($2, NULL, 'suspense', 0), ($3, NULL, 'penalty_revenue', 0)`,
      [walletId, suspenseId, penaltyRevenueId, userId],
    );
  });

  async function fundWallet(amount: bigint): Promise<void> {
    const transactionId = randomUUID();
    await pool.query(
      `INSERT INTO transactions (id, reference, user_id, kind, status, step, amount_xaf, counterparty)
       VALUES ($1, $2, $3, 'refund', 'success', 'completed', $4::bigint, 'Test funding')`,
      [transactionId, `TXN_${randomUUID().replaceAll('-', '').slice(0, 10)}`, userId, amount.toString()],
    );
    const client = await pool.connect();
    try {
      await client.query('BEGIN');
      const { postEntries } = await import('../ledger/post-entries.js');
      await postEntries(client, transactionId, [
        { accountId: suspenseId, amountXaf: -amount },
        { accountId: walletId, amountXaf: amount },
      ]);
      await client.query('COMMIT');
    } catch (error) {
      await client.query('ROLLBACK').catch(() => undefined);
      throw error;
    } finally {
      client.release();
    }
  }

  async function makePot(options: { goal?: bigint; amount?: bigint; autoSave?: boolean; penaltyPct?: number } = {}): Promise<PotRow> {
    return createPot(pool, {
      userId,
      name: 'Travel',
      goalXaf: options.goal ?? 10_000n,
      rhythm: 'daily',
      amountXaf: options.amount ?? 1_000n,
      penaltyPct: options.penaltyPct ?? 10,
      autoSave: options.autoSave ?? false,
    });
  }

  async function makeDue(pot: PotRow, dueCount = 1, interval = '1 minute'): Promise<Date> {
    await pool.query(
      `UPDATE savings_pots SET next_due_at = now() - ($2::integer * $3::interval) WHERE id = $1`,
      [pot.id, dueCount, interval],
    );
    return new Date(Date.now() + 1_000);
  }

  async function balance(accountId: string): Promise<bigint> {
    const result = await pool.query<{ balance_xaf: string }>('SELECT balance_xaf::text FROM accounts WHERE id = $1', [accountId]);
    return BigInt(result.rows[0]!.balance_xaf);
  }

  test('manual deposit moves wallet funds to the pot account and records an event', async () => {
    await fundWallet(5_000n);
    const pot = await makePot({ goal: 3_000n });
    const result = await depositIntoPot(pool, {
      userId,
      potId: pot.id,
      idempotencyKey: randomUUID(),
      amountXaf: 4_000n,
    });
    expect(result.transaction.amount_xaf).toBe('3000');
    expect(result.pot.status).toBe('completed');
    expect(BigInt(result.pot.balance_xaf)).toBe(3_000n);
    expect(await balance(walletId)).toBe(2_000n);
    expect((await getPotEvents(pool, userId, pot.id)).map((event) => event.type)).toEqual(['deposit']);
  });

  test('daily auto-save transfers the scheduled amount and advances the streak', async () => {
    await fundWallet(5_000n);
    const pot = await makePot({ autoSave: true });
    const now = await makeDue(pot);
    expect(await runSavingsScheduler(pool, silentLogger, now)).toBe(1);
    const current = await getPot(pool, userId, pot.id);
    expect(current?.streak).toBe(1);
    expect(BigInt(current!.balance_xaf)).toBe(1_000n);
    expect(await balance(walletId)).toBe(4_000n);
    expect((await getPotEvents(pool, userId, pot.id))[0]?.type).toBe('auto_save');
  });

  test('a scheduler run catches up no more than three overdue cycles', async () => {
    await fundWallet(10_000n);
    const pot = await makePot({ autoSave: true, amount: 1_000n, goal: 10_000n });
    const now = await makeDue(pot, 5, '1 day');
    await runSavingsScheduler(pool, silentLogger, now);
    const current = await getPot(pool, userId, pot.id);
    expect(current?.streak).toBe(3);
    expect(BigInt(current!.balance_xaf)).toBe(3_000n);
    expect((await getPotEvents(pool, userId, pot.id)).filter((event) => event.type === 'auto_save')).toHaveLength(3);
  });

  test('a missed cycle charges the configured penalty, capped by the wallet balance', async () => {
    await fundWallet(100n);
    const pot = await makePot({ autoSave: false, amount: 10_000n, penaltyPct: 25 });
    const now = await makeDue(pot);
    await runSavingsScheduler(pool, silentLogger, now);
    expect(await balance(walletId)).toBe(0n);
    expect(await balance(penaltyRevenueId)).toBe(100n);
    const events = await getPotEvents(pool, userId, pot.id);
    expect(events.map((event) => [event.type, event.amount_xaf])).toEqual([
      ['penalty', '100'],
      ['missed', '10000'],
    ]);
    const penaltyTransaction = await pool.query<{ counterparty: string; amount_xaf: string }>(
      `SELECT counterparty, amount_xaf::text FROM transactions WHERE kind = 'pot_penalty' AND savings_pot_id = $1`,
      [pot.id],
    );
    expect(penaltyTransaction.rows).toEqual([{ counterparty: 'Savings penalty', amount_xaf: '100' }]);
  });

  test('two overlapping scheduler runs cannot process the same due cycle twice', async () => {
    await fundWallet(100n);
    const pot = await makePot({ autoSave: false, amount: 1_000n, penaltyPct: 10 });
    const now = await makeDue(pot);
    await Promise.all([
      runSavingsScheduler(pool, silentLogger, now),
      runSavingsScheduler(pool, silentLogger, now),
    ]);
    const events = await getPotEvents(pool, userId, pot.id);
    expect(events.filter((event) => event.type === 'missed')).toHaveLength(1);
    expect(events.filter((event) => event.type === 'penalty')).toHaveLength(1);
    expect(await balance(walletId)).toBe(0n);
    expect(await balance(penaltyRevenueId)).toBe(100n);
  });

  test('collect before reaching the goal is refused', async () => {
    await fundWallet(5_000n);
    const pot = await makePot({ goal: 4_000n });
    await depositIntoPot(pool, { userId, potId: pot.id, idempotencyKey: randomUUID(), amountXaf: 1_000n });
    await expect(collectPot(pool, { userId, potId: pot.id, idempotencyKey: randomUUID() }))
      .rejects.toMatchObject({ code: 'POT_GOAL_NOT_REACHED' });
  });

  test('quit preview equals the fee and wallet credit recorded by quit', async () => {
    await fundWallet(10_000n);
    const pot = await makePot({ goal: 10_000n });
    await depositIntoPot(pool, { userId, potId: pot.id, idempotencyKey: randomUUID(), amountXaf: 5_000n });
    const preview = await quitCostPreview(pool, userId, pot.id);
    const result = await quitPot(pool, { userId, potId: pot.id, idempotencyKey: randomUUID() });
    expect(result.transaction.fee_xaf).toBe(preview.costXaf);
    expect(await balance(walletId)).toBe(10_000n - 5_000n + BigInt(preview.payoutXaf));
    expect(result.pot.status).toBe('closed');
  });
});

import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

import { Pool } from 'pg';
import { afterAll, afterEach, beforeAll, beforeEach, describe, expect, test } from 'vitest';

import { FakeRail } from '../rails/FakeRail.js';
import { auditLedger } from '../audit.js';
import { processDepositWebhook } from '../routes/deposits.js';
import { ApiError } from '../errors.js';
import {
  calculateTransferFee,
  loadTransfer,
  prepareTransfer,
  startTransferRailAction,
  type TransferInput,
} from './transfers.js';

const testDatabaseUrl = process.env.TEST_DATABASE_URL;

test('transfer fees round up to an integer XAF', () => {
  expect(calculateTransferFee(1_000n, 250n)).toBe(25n);
  expect(calculateTransferFee(1_001n, 250n)).toBe(26n);
  expect(calculateTransferFee(1_000n, 350n)).toBe(35n);
  expect(calculateTransferFee(1_001n, 350n)).toBe(36n);
});

describe.skipIf(!testDatabaseUrl)('FakeRail transfer flows', () => {
  let adminPool: Pool;
  let pool: Pool;
  let schemaName = '';
  let senderId = '';
  let receiverId = '';
  let senderWalletId = '';
  let receiverWalletId = '';
  let systemIds: Record<string, string>;

  beforeAll(async () => {
    schemaName = `lbpay_transfer_test_${randomUUID().replaceAll('-', '')}`;
    adminPool = new Pool({ connectionString: testDatabaseUrl });
    await adminPool.query(`CREATE SCHEMA "${schemaName}"`);
    pool = new Pool({ connectionString: testDatabaseUrl, options: `-c search_path=${schemaName}` });
    for (const migrationName of ['001_core.sql', '002_deposits.sql', '002_savings.sql', '003_transfers.sql', '004_sync.sql', '005_query_indexes.sql']) {
      await pool.query(await readFile(join(process.cwd(), 'migrations', migrationName), 'utf8'));
    }
  });

  afterAll(async () => {
    await auditLedger(pool, () => undefined);
    await pool?.end();
    if (schemaName) await adminPool?.query(`DROP SCHEMA "${schemaName}" CASCADE`);
    await adminPool?.end();
  });

  afterEach(async () => {
    if (pool) expect(await auditLedger(pool, () => undefined)).toBe(true);
  });

  beforeEach(async () => {
    await pool.query('TRUNCATE ledger_entries, transactions, accounts, users CASCADE');
    senderId = randomUUID();
    receiverId = randomUUID();
    senderWalletId = randomUUID();
    receiverWalletId = randomUUID();
    await pool.query(
      `INSERT INTO users (id, phone, handle) VALUES ($1, '237670000001', 'sender'), ($2, '237670000002', 'receiver')`,
      [senderId, receiverId],
    );
    systemIds = {
      suspense: randomUUID(),
      fee_revenue: randomUUID(),
      float_mtn: randomUUID(),
      float_orange: randomUUID(),
    };
    await pool.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf) VALUES
       ($1, $5, 'wallet', 100000), ($2, $6, 'wallet', 1000),
       ($3, NULL, 'suspense', 0), ($4, NULL, 'fee_revenue', 0),
       ($7, NULL, 'float_mtn', 0), ($8, NULL, 'float_orange', 0)`,
      [senderWalletId, receiverWalletId, systemIds.suspense, systemIds.fee_revenue,
        senderId, receiverId, systemIds.float_mtn, systemIds.float_orange],
    );
  });

  function walletInput(overrides: Partial<TransferInput> = {}): TransferInput {
    return {
      userId: senderId,
      idempotencyKey: randomUUID(),
      to: '237677777777',
      recipientPhone: '237677777777',
      recipientNetwork: 'mtn',
      amountXaf: 1_000n,
      payWith: 'wallet',
      ...overrides,
    };
  }

  async function balance(accountId: string): Promise<bigint> {
    const result = await pool.query<{ balance_xaf: string }>(
      'SELECT balance_xaf::text FROM accounts WHERE id = $1',
      [accountId],
    );
    return BigInt(result.rows[0]!.balance_xaf);
  }

  test('wallet to wallet succeeds immediately and credits the other wallet', async () => {
    const result = await prepareTransfer(pool, walletInput({ to: '@receiver', recipientHandle: 'receiver' }));
    expect(result.transaction.status).toBe('success');
    expect(result.transaction.step).toBe('completed');
    expect(await balance(senderWalletId)).toBe(99_000n);
    expect(await balance(receiverWalletId)).toBe(2_000n);
  });

  test('wallet payout succeeds and posts balanced entries', async () => {
    const rail = new FakeRail();
    const input = walletInput();
    const prepared = await prepareTransfer(pool, input);
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    const current = await loadTransfer(pool, prepared.transaction.id);
    expect(current?.status).toBe('success');
    expect(await balance(senderWalletId)).toBe(98_975n);
    expect(await balance(systemIds.suspense)).toBe(0n);
    expect(await balance(systemIds.float_mtn)).toBe(1_000n);
    expect(await balance(systemIds.fee_revenue)).toBe(25n);
    const ledger = await pool.query<{ total: string }>(
      'SELECT COALESCE(SUM(amount_xaf), 0)::text AS total FROM ledger_entries',
    );
    expect(BigInt(ledger.rows[0]!.total)).toBe(0n);
  });

  test('a failed wallet payout refunds exactly once', async () => {
    const rail = new FakeRail();
    const input = walletInput({ amountXaf: 1_013n });
    const prepared = await prepareTransfer(pool, input);
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    const current = await loadTransfer(pool, prepared.transaction.id);
    await startTransferRailAction(pool, rail, current!, input);
    const refunds = await pool.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM transactions WHERE kind = 'refund' AND related_transaction_id = $1`,
      [prepared.transaction.id],
    );
    expect(current?.status).toBe('failed');
    expect(BigInt(refunds.rows[0]!.count)).toBe(1n);
    expect(await balance(senderWalletId)).toBe(100_000n);
  });

  test('a payout timeout remains pending and a later webhook settles it', async () => {
    const rail = new FakeRail();
    const input = walletInput();
    const prepared = await prepareTransfer(pool, input);
    rail.simulateTimeoutOnce('payout');
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    expect((await loadTransfer(pool, prepared.transaction.id))?.status).toBe('pending');
    const railReference = rail.findReference(prepared.transaction.reference);
    expect(railReference).toBeTruthy();
    await processDepositWebhook(pool, rail, rail.simulateWebhook(railReference!, 'success'));
    expect((await loadTransfer(pool, prepared.transaction.id))?.status).toBe('success');
  });

  test('the same idempotency key creates only one transfer', async () => {
    const input = walletInput({ to: '@receiver', recipientHandle: 'receiver', idempotencyKey: randomUUID() });
    const first = await prepareTransfer(pool, input);
    const second = await prepareTransfer(pool, input);
    expect(first.created).toBe(true);
    expect(second.created).toBe(false);
    expect(second.transaction.id).toBe(first.transaction.id);
    expect(await balance(senderWalletId)).toBe(99_000n);
  });

  test('parallel wallet payouts cannot reserve more than the wallet balance', async () => {
    const inputs = [
      walletInput({ amountXaf: 60_000n }),
      walletInput({ amountXaf: 60_000n }),
    ];
    const results = await Promise.allSettled(inputs.map((input) => prepareTransfer(pool, input)));
    expect(results.filter((result) => result.status === 'fulfilled')).toHaveLength(1);
    expect(results.filter((result) => result.status === 'rejected')).toHaveLength(1);
    expect(await balance(senderWalletId)).toBe(38_500n);
  });

  test('self transfer is rejected', async () => {
    await expect(
      prepareTransfer(pool, walletInput({ to: '@sender', recipientHandle: 'sender' })),
    ).rejects.toMatchObject({ code: 'SELF_TRANSFER' });
  });

  test('below-minimum transfer is rejected', async () => {
    await expect(prepareTransfer(pool, walletInput({ amountXaf: 999n }))).rejects.toMatchObject({
      code: 'AMOUNT_INVALID',
    });
  });

  test('the daily outgoing cap is enforced', async () => {
    await pool.query(
      `INSERT INTO transactions (id, reference, user_id, kind, status, amount_xaf, idempotency_key)
       VALUES ($1, 'TXN_1234567890', $2, 'wallet_transfer', 'success', 490000, $3)`,
      [randomUUID(), senderId, randomUUID()],
    );
    await expect(
      prepareTransfer(pool, walletInput({ amountXaf: 11_000n })),
    ).rejects.toMatchObject({ code: 'DAILY_OUT_LIMIT_REACHED' });
  });

  test('MoMo to MoMo succeeds through collect then payout', async () => {
    await pool.query('UPDATE accounts SET balance_xaf = -5000 WHERE id = $1', [systemIds.float_orange]);
    const rail = new FakeRail();
    const input = walletInput({
      to: '237699999999',
      recipientPhone: '237699999999',
      recipientNetwork: 'orange',
      payWith: 'mtn',
      payerPhone: '237670000000',
    });
    const prepared = await prepareTransfer(pool, input);
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    expect((await loadTransfer(pool, prepared.transaction.id))?.status).toBe('success');
    expect(await balance(systemIds.suspense)).toBe(0n);
    expect(await balance(systemIds.fee_revenue)).toBe(35n);
    expect(await balance(systemIds.float_orange)).toBe(-4_000n);
  });

  test('MoMo to MoMo failed payout refunds the caller wallet once', async () => {
    await pool.query('UPDATE accounts SET balance_xaf = -5000 WHERE id = $1', [systemIds.float_orange]);
    const rail = new FakeRail();
    const input = walletInput({
      to: '237699999999',
      recipientPhone: '237699999999',
      recipientNetwork: 'orange',
      amountXaf: 1_013n,
      payWith: 'mtn',
      payerPhone: '237670000000',
    });
    const prepared = await prepareTransfer(pool, input);
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    expect((await loadTransfer(pool, prepared.transaction.id))?.status).toBe('failed');
    expect(await balance(senderWalletId)).toBe(101_049n);
    expect(await balance(systemIds.suspense)).toBe(0n);
    const refunds = await pool.query<{ count: string }>(
      `SELECT COUNT(*)::text AS count FROM transactions WHERE kind = 'refund' AND related_transaction_id = $1`,
      [prepared.transaction.id],
    );
    expect(BigInt(refunds.rows[0]!.count)).toBe(1n);
  });

  test('MoMo collection failure stops before payout and leaves the payer unchanged', async () => {
    const rail = new FakeRail();
    // 1,075 + ceil(3.5%) = 1,113, which FakeRail rejects at collection.
    const input = walletInput({
      to: '237699999999',
      recipientPhone: '237699999999',
      recipientNetwork: 'orange',
      amountXaf: 1_075n,
      payWith: 'mtn',
      payerPhone: '237670000000',
    });
    const prepared = await prepareTransfer(pool, input);
    await startTransferRailAction(pool, rail, prepared.transaction, input);
    const current = await loadTransfer(pool, prepared.transaction.id);
    expect(current?.status).toBe('failed');
    expect(current?.step).toBe('failed');
    expect(rail.findReference(`${prepared.transaction.reference}-PAYOUT`)).toBeUndefined();
    expect(await balance(senderWalletId)).toBe(100_000n);
  });

  test('MoMo transfer fails before collection when receiver float is insufficient', async () => {
    const rail = new FakeRail();
    const input = walletInput({
      to: '237699999999',
      recipientPhone: '237699999999',
      recipientNetwork: 'orange',
      payWith: 'mtn',
      payerPhone: '237670000000',
    });
    const prepared = await prepareTransfer(pool, input);
    if (prepared.transaction.status === 'pending') await startTransferRailAction(pool, rail, prepared.transaction, input);
    expect(prepared.transaction.status).toBe('failed');
    expect(prepared.transaction.error_code).toBe('RAIL_UNAVAILABLE');
    expect(rail.findReference(`${prepared.transaction.reference}-COLLECT`)).toBeUndefined();
  });
});

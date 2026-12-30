import { afterAll, afterEach, describe, expect, it } from 'vitest';
import type { Pool, PoolClient, QueryResult } from 'pg';

import { FakeRail } from '../rails/FakeRail.js';
import { processDepositWebhook } from '../routes/deposits.js';
import { auditLedger } from '../audit.js';
import { calculateDepositFee, type DepositRow } from './deposits.js';

const accountIds = {
  wallet: '00000000-0000-4000-8000-000000000001',
  float_mtn: '00000000-0000-4000-8000-000000000002',
  fee_revenue: '00000000-0000-4000-8000-000000000003',
};

function makeTestPool(transaction: DepositRow) {
  const accounts = [
    { id: accountIds.wallet, kind: 'wallet', balance_xaf: '0' },
    { id: accountIds.float_mtn, kind: 'float_mtn', balance_xaf: '0' },
    { id: accountIds.fee_revenue, kind: 'fee_revenue', balance_xaf: '0' },
  ];
  const entries: Array<{ accountId: string; amountXaf: bigint }> = [];
  const webhookEvents = new Set<string>();
  const runAuditQuery = (normalized: string): unknown[] | null => {
    if (normalized.startsWith('select t.id, t.reference')) {
      const total = entries.reduce((sum, entry) => sum + entry.amountXaf, 0n);
      return total === 0n ? [] : [{ id: transaction.id, reference: transaction.reference, ledger_sum_xaf: total.toString() }];
    }
    if (normalized.startsWith('select a.id, a.kind') && normalized.includes('from accounts a left join ledger_entries')) {
      const problems = accounts.flatMap((account) => {
        const ledgerTotal = entries.filter((entry) => entry.accountId === account.id).reduce((sum, entry) => sum + entry.amountXaf, 0n);
        return BigInt(account.balance_xaf) === ledgerTotal ? [] : [{ id: account.id, balance_xaf: account.balance_xaf, ledger_sum_xaf: ledgerTotal.toString() }];
      });
      return problems;
    }
    if (normalized.startsWith('select id, kind, balance_xaf') && normalized.includes("kind in ('wallet', 'savings_pot')")) return [];
    if (normalized.startsWith('select coalesce(sum(balance_xaf)')) {
      const total = accounts.reduce((sum, account) => sum + BigInt(account.balance_xaf), 0n);
      return total === 0n ? [] : [{ total_balance_xaf: total.toString() }];
    }
    return null;
  };
  const client = {
    release() {},
    async query<T = unknown>(sql: string, values: unknown[] = []): Promise<QueryResult<T>> {
      const normalized = sql.replace(/\s+/g, ' ').trim().toLowerCase();
      let rows: unknown[] = [];
      if (normalized.startsWith('select id from transactions where reference')) {
        rows = values[0] === transaction.reference ? [{ id: transaction.id }] : [];
      } else if (normalized.startsWith('insert into webhook_events')) {
        const eventId = String(values[0]);
        if (!webhookEvents.has(eventId)) {
          webhookEvents.add(eventId);
          rows = [{ id: eventId }];
        }
      } else if (normalized.startsWith('delete from webhook_events')) {
        webhookEvents.delete(String(values[0]));
      } else if (runAuditQuery(normalized) !== null) {
        rows = runAuditQuery(normalized) ?? [];
      } else if (normalized.includes('from transactions where id = $1 for update')) {
        rows = values[0] === transaction.id ? [{ ...transaction }] : [];
      } else if (normalized.includes('from accounts') && normalized.includes('owner_user_id = $1')) {
        rows = accounts.map(({ id, kind }) => ({ id, kind }));
      } else if (normalized.includes('from accounts') && normalized.includes('where id = any($1::uuid[])')) {
        rows = accounts
          .filter((account) => (values[0] as string[]).includes(account.id))
          .map(({ id, kind, balance_xaf }) => ({ id, kind, balance_xaf }));
      } else if (normalized.startsWith('update accounts set balance_xaf')) {
        const account = accounts.find((value) => value.id === values[0]);
        if (account) account.balance_xaf = String(values[1]);
      } else if (normalized.startsWith('insert into ledger_entries')) {
        entries.push({ accountId: String(values[1]), amountXaf: BigInt(String(values[2])) });
      } else if (normalized.startsWith('update transactions') && normalized.includes("set status = 'success'")) {
        transaction.status = 'success';
        transaction.step = 'completed';
        transaction.rail_reference = String(values[1]);
      } else if (normalized.startsWith('begin') || normalized === 'commit' || normalized === 'rollback') {
        // Transaction boundaries are exercised by the real service code.
      } else {
        throw new Error(`Unexpected test query: ${normalized}`);
      }
      return {
        rows: rows as T[],
        rowCount: rows.length,
        command: 'SELECT',
        oid: 0,
        fields: [],
      };
    },
  };
  const pool = {
    connect: async () => client,
    query: client.query.bind(client),
  } as unknown as Pool;
  return { pool, accounts, entries, client: client as unknown as PoolClient };
}

let testDb: ReturnType<typeof makeTestPool> | undefined;

describe('deposit accounting', () => {
  afterEach(async () => {
    if (testDb) expect(await auditLedger(testDb.pool, () => undefined)).toBe(true);
  });

  afterAll(async () => {
    if (testDb) expect(await auditLedger(testDb.pool, () => undefined)).toBe(true);
  });

  it('rounds the 1.6% fee up to the next whole XAF', () => {
    expect(calculateDepositFee(1_000n)).toBe(16n);
    expect(calculateDepositFee(1_001n)).toBe(17n);
    expect(calculateDepositFee(500_000n)).toBe(8_000n);
    expect(() => calculateDepositFee(999n)).toThrow(RangeError);
    expect(() => calculateDepositFee(500_001n)).toThrow(RangeError);
  });

  it('credits the wallet once when the success webhook arrives three times', async () => {
    const transaction: DepositRow = {
      id: '00000000-0000-4000-8000-000000000011',
      reference: 'TXN_0123456789',
      user_id: '00000000-0000-4000-8000-000000000021',
      kind: 'deposit',
      status: 'pending',
      step: 'awaiting_approval',
      amount_xaf: '1000',
      fee_xaf: '16',
      network: 'mtn',
      rail_reference: 'unassigned',
      error_code: null,
      ussd_hint: '*126#',
      created_at: new Date(),
    };
    testDb = makeTestPool(transaction);
    const rail = new FakeRail();
    const collected = await rail.collect({
      amount: 1_000n,
      phone: '237677777777',
      description: 'deposit test',
      externalReference: transaction.reference,
    });
    const webhook = rail.simulateWebhook(collected.railReference, 'success');

    await processDepositWebhook(testDb.pool, rail, webhook);
    await processDepositWebhook(testDb.pool, rail, webhook);
    await processDepositWebhook(testDb.pool, rail, webhook);

    const balance = (id: string) => BigInt(testDb.accounts.find((account) => account.id === id)!.balance_xaf);
    expect(transaction.status).toBe('success');
    expect(balance(accountIds.wallet)).toBe(984n);
    expect(balance(accountIds.fee_revenue)).toBe(16n);
    expect(balance(accountIds.float_mtn)).toBe(-1_000n);
    expect(testDb.entries).toHaveLength(3);
    expect(testDb.entries.reduce((sum, entry) => sum + entry.amountXaf, 0n)).toBe(0n);
  });

  it('credits a late success after a deposit was marked expired', async () => {
    const transaction: DepositRow = {
      id: '00000000-0000-4000-8000-000000000012',
      reference: 'TXN_1123456789',
      user_id: '00000000-0000-4000-8000-000000000022',
      kind: 'deposit',
      status: 'failed',
      step: 'expired',
      amount_xaf: '1000',
      fee_xaf: '16',
      network: 'mtn',
      rail_reference: 'unassigned',
      error_code: 'DEPOSIT_EXPIRED',
      ussd_hint: '*126#',
      created_at: new Date(Date.now() - 11 * 60_000),
    };
    testDb = makeTestPool(transaction);
    const rail = new FakeRail();
    const collected = await rail.collect({
      amount: 1_000n,
      phone: '237677777777',
      description: 'late deposit test',
      externalReference: transaction.reference,
    });
    await processDepositWebhook(testDb.pool, rail, rail.simulateWebhook(collected.railReference, 'success'));

    expect(transaction.status).toBe('success');
    expect(BigInt(testDb.accounts.find((account) => account.id === accountIds.wallet)!.balance_xaf)).toBe(984n);
    expect(testDb.entries.reduce((sum, entry) => sum + entry.amountXaf, 0n)).toBe(0n);
  });
});

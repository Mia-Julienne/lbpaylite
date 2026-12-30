import 'dotenv/config';

import { Pool } from 'pg';

export interface AuditFailure {
  check: string;
  rows: unknown[];
}

export async function auditLedger(pool: Pool, write: (line: string) => void = console.log): Promise<boolean> {
  const client = await pool.connect();
  const failures: AuditFailure[] = [];
  const checks: Array<{ name: string; sql: string }> = [
    {
      name: 'transactions with unbalanced ledger entries',
      sql: `SELECT t.id, t.reference, COALESCE(SUM(le.amount_xaf), 0)::text AS ledger_sum_xaf
              FROM transactions t LEFT JOIN ledger_entries le ON le.transaction_id = t.id
             GROUP BY t.id, t.reference
            HAVING COALESCE(SUM(le.amount_xaf), 0) <> 0
             ORDER BY t.reference`,
    },
    {
      name: 'accounts whose balance differs from ledger entries',
      sql: `SELECT a.id, a.kind, a.balance_xaf::text AS balance_xaf,
                   COALESCE(SUM(le.amount_xaf), 0)::text AS ledger_sum_xaf
              FROM accounts a LEFT JOIN ledger_entries le ON le.account_id = a.id
             GROUP BY a.id, a.kind, a.balance_xaf
            HAVING a.balance_xaf <> COALESCE(SUM(le.amount_xaf), 0)
             ORDER BY a.id`,
    },
    {
      name: 'negative wallet or savings pot accounts',
      sql: `SELECT id, kind, balance_xaf::text AS balance_xaf
              FROM accounts WHERE kind IN ('wallet', 'savings_pot') AND balance_xaf < 0
             ORDER BY id`,
    },
    {
      name: 'non-zero total account balance',
      sql: `SELECT COALESCE(SUM(balance_xaf), 0)::text AS total_balance_xaf
              FROM accounts HAVING COALESCE(SUM(balance_xaf), 0) <> 0`,
    },
  ];

  try {
    await client.query('BEGIN ISOLATION LEVEL REPEATABLE READ READ ONLY');
    for (const check of checks) {
      const result = await client.query(check.sql);
      if (result.rows.length > 0) failures.push({ check: check.name, rows: result.rows });
    }
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
  if (failures.length === 0) {
    write('PASS');
    return true;
  }
  for (const failure of failures) write(`${failure.check}: ${JSON.stringify(failure.rows)}`);
  return false;
}

async function main(): Promise<void> {
  const connectionString = process.env.DATABASE_URL;
  if (!connectionString) throw new Error('DATABASE_URL is required to run the ledger audit.');
  const pool = new Pool({ connectionString });
  try {
    if (!(await auditLedger(pool))) process.exitCode = 1;
  } finally {
    await pool.end();
  }
}

if (process.argv[1]?.replaceAll('\\', '/').endsWith('/audit.js')) {
  void main().catch((error: unknown) => {
    const message = error instanceof Error && error.message ? error.message : 'Ledger audit failed.';
    const code = error && typeof error === 'object' && 'code' in error ? String(error.code) : undefined;
    console.error(code ? `${message} (${code})` : message);
    process.exitCode = 1;
  });
}

import 'dotenv/config';

import { Pool } from 'pg';

import { loadConfig } from './config.js';

const config = loadConfig();
const pool = new Pool({ connectionString: config.DATABASE_URL });

const checks = [
  {
    name: 'transactions list',
    expected: ['transactions_user_server_seq_idx'],
    sql: 'SELECT id FROM transactions WHERE user_id = $1 ORDER BY server_seq DESC LIMIT $2',
    values: ['00000000-0000-4000-8000-000000000001', 30],
  },
  {
    name: 'sync change feed',
    expected: [
      'accounts_owner_kind_server_seq_idx',
      'transactions_user_server_seq_idx',
      'pay_links_user_server_seq_idx',
      'savings_pots_user_server_seq_idx',
      'pot_events_pot_server_seq_idx',
    ],
    sql: `WITH changes AS (
      SELECT a.server_seq FROM accounts a
       WHERE a.owner_user_id = $2 AND a.kind = 'wallet' AND a.server_seq > $1::bigint
      UNION ALL
      SELECT t.server_seq FROM transactions t
       WHERE t.user_id = $2 AND t.server_seq > $1::bigint
      UNION ALL
      SELECT pl.server_seq FROM pay_links pl
       WHERE pl.user_id = $2 AND pl.server_seq > $1::bigint
      UNION ALL
      SELECT GREATEST(p.server_seq, a.server_seq)
        FROM savings_pots p JOIN accounts a ON a.id = p.account_id
       WHERE p.user_id = $2 AND GREATEST(p.server_seq, a.server_seq) > $1::bigint
      UNION ALL
      SELECT e.server_seq FROM pot_events e JOIN savings_pots p ON p.id = e.pot_id
       WHERE p.user_id = $2 AND e.server_seq > $1::bigint
    ) SELECT server_seq FROM changes ORDER BY server_seq LIMIT 201`,
    values: ['0', '00000000-0000-4000-8000-000000000001'],
  },
];

try {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    await client.query('SET LOCAL enable_seqscan = off');
    let failed = false;
    for (const check of checks) {
      const result = await client.query(`EXPLAIN (FORMAT JSON) ${check.sql}`, check.values);
      const plan = JSON.stringify(result.rows);
      const missing = check.expected.filter((indexName) => !plan.includes(indexName));
      if (missing.length) {
        failed = true;
        console.error(`FAIL ${check.name}: missing index plan(s): ${missing.join(', ')}`);
        console.error(plan);
      } else {
        console.log(`PASS ${check.name}: ${check.expected.join(', ')}`);
      }
    }
    await client.query('ROLLBACK');
    if (failed) process.exitCode = 1;
  } finally {
    client.release();
  }
} catch (error) {
  console.error('Index verification failed. Run migrations and check DATABASE_URL.');
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
} finally {
  await pool.end();
}

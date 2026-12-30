import 'dotenv/config';

import { randomUUID } from 'node:crypto';
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';

import { Pool } from 'pg';
import { afterAll, beforeAll } from 'vitest';

import { auditLedger } from './audit.js';

const databaseUrl = process.env.TEST_DATABASE_URL;
if (databaseUrl) {
  const adminPool = new Pool({ connectionString: databaseUrl });
  const schemaName = `lbpay_file_audit_${randomUUID().replaceAll('-', '')}`;
  let auditPool: Pool | undefined;
  beforeAll(async () => {
    await adminPool.query(`CREATE SCHEMA "${schemaName}"`);
    auditPool = new Pool({ connectionString: databaseUrl, options: `-c search_path=${schemaName}` });
    for (const migrationName of ['001_core.sql', '002_deposits.sql', '002_savings.sql', '003_transfers.sql', '004_sync.sql', '005_query_indexes.sql']) {
      await auditPool.query(await readFile(join(process.cwd(), 'migrations', migrationName), 'utf8'));
    }
  });
  afterAll(async () => {
    try {
      if (!auditPool) return;
      const passed = await auditLedger(auditPool, (line) => console.log(`[ledger audit] ${line}`));
      if (!passed) throw new Error('Ledger audit found inconsistent rows.');
    } finally {
      await auditPool?.end();
      await adminPool.query(`DROP SCHEMA IF EXISTS "${schemaName}" CASCADE`);
      await adminPool.end();
    }
  });
}

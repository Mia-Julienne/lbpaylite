import 'dotenv/config';

import { Pool } from 'pg';
import { afterAll } from 'vitest';

import { auditLedger } from './audit.js';

const databaseUrl = process.env.TEST_DATABASE_URL;
if (databaseUrl) {
  const auditPool = new Pool({ connectionString: databaseUrl });
  afterAll(async () => {
    try {
      const passed = await auditLedger(auditPool, (line) => console.log(`[ledger audit] ${line}`));
      if (!passed) throw new Error('Ledger audit found inconsistent rows.');
    } finally {
      await auditPool.end();
    }
  });
}

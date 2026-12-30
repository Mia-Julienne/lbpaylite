import { readdir, readFile } from 'node:fs/promises';
import { join } from 'node:path';

import { Pool } from 'pg';

import { loadConfig } from './config.js';

async function migrate(): Promise<void> {
  const config = loadConfig();
  const pool = new Pool({ connectionString: config.DATABASE_URL });
  const client = await pool.connect();

  try {
    await client.query('BEGIN');
    await client.query('SELECT pg_advisory_xact_lock($1)', [73194201]);
    await client.query(`
      CREATE TABLE IF NOT EXISTS schema_migrations (
        version text PRIMARY KEY,
        applied_at timestamptz NOT NULL DEFAULT now()
      )
    `);

    const directory = join(process.cwd(), 'migrations');
    const files = (await readdir(directory))
      .filter((file) => /^\d+_[a-z0-9_-]+\.sql$/i.test(file))
      .sort();
    const visitedLegacyVersions = new Set<string>();
    for (const file of files) {
      const legacyVersion = file.slice(0, file.indexOf('_'));
      const version = file.slice(0, -'.sql'.length);
      const isFirstForLegacyVersion = !visitedLegacyVersions.has(legacyVersion);
      visitedLegacyVersions.add(legacyVersion);
      const applied = await client.query(
        'SELECT 1 FROM schema_migrations WHERE version = $1',
        [version],
      );
      if (applied.rowCount) continue;

      if (isFirstForLegacyVersion) {
        const legacyApplied = await client.query(
          'SELECT 1 FROM schema_migrations WHERE version = $1',
          [legacyVersion],
        );
        if (legacyApplied.rowCount) {
          await client.query('INSERT INTO schema_migrations (version) VALUES ($1) ON CONFLICT DO NOTHING', [version]);
          continue;
        }
      }

      const sql = await readFile(join(directory, file), 'utf8');
      await client.query(sql);
      await client.query('INSERT INTO schema_migrations (version) VALUES ($1)', [version]);
    }

    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK');
    throw error;
  } finally {
    client.release();
    await pool.end();
  }
}

try {
  await migrate();
  console.info('Database migrations completed.');
} catch (error) {
  console.error('Database migration failed.');
  console.error(error instanceof Error ? error.message : error);
  process.exitCode = 1;
}

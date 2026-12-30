import { Pool } from 'pg';

import { createApp } from './app.js';
import { loadConfig } from './config.js';
import { logger } from './logger.js';
import { CampayRail } from './rails/CampayRail.js';
import { FakeRail } from './rails/FakeRail.js';
import type { MoneyRail } from './rails/MoneyRail.js';
import { expireOverdueDeposits } from './services/deposits.js';

const config = loadConfig();
const pool = new Pool({ connectionString: config.DATABASE_URL });
const rail: MoneyRail =
  config.RAIL === 'campay'
    ? new CampayRail({
        baseUrl: config.CAMPAY_BASE_URL!,
        username: config.CAMPAY_USERNAME!,
        password: config.CAMPAY_PASSWORD!,
        webhookKey: config.CAMPAY_WEBHOOK_KEY!,
        markPending: async (externalReference) => {
          await pool.query(
            `UPDATE transactions SET status = 'pending', step = 'collecting', updated_at = now()
              WHERE reference = $1 AND kind = 'deposit' AND status = 'pending'`,
            [externalReference],
          );
        },
        lookupByExternalReference: async (externalReference) => {
          const result = await pool.query<{ rail_reference: string | null }>(
            `SELECT rail_reference FROM transactions WHERE reference = $1 AND kind = 'deposit'`,
            [externalReference],
          );
          const railReference = result.rows[0]?.rail_reference;
          return railReference ? { railReference } : null;
        },
        expectedAmount: async (externalReference) => {
          const result = await pool.query<{ amount_xaf: string }>(
            `SELECT amount_xaf::text FROM transactions WHERE reference = $1 AND kind = 'deposit'`,
            [externalReference],
          );
          return result.rows[0] ? BigInt(result.rows[0].amount_xaf) : null;
        },
      })
    : new FakeRail();
const app = createApp({ pool, config, logger, rail });
const expirationTimer = setInterval(() => {
  void expireOverdueDeposits(pool).catch((error: unknown) => {
    logger.error({ errorName: error instanceof Error ? error.name : 'UnknownError' }, 'deposit expiration job failed');
  });
}, 60_000);
expirationTimer.unref();
const server = app.listen(config.PORT, () => {
  logger.info({ port: config.PORT }, 'API listening');
});

async function shutdown(signal: string): Promise<void> {
  logger.info({ signal }, 'shutting down API');
  clearInterval(expirationTimer);
  server.close(async (error) => {
    if (error) logger.error({ error }, 'HTTP server close failed');
    await pool.end();
    process.exit(error ? 1 : 0);
  });
}

process.once('SIGINT', () => void shutdown('SIGINT'));
process.once('SIGTERM', () => void shutdown('SIGTERM'));

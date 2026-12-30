import { Pool } from 'pg';
import cron from 'node-cron';

import { createApp } from './app.js';
import { loadConfig } from './config.js';
import { logger } from './logger.js';
import { CampayRail } from './rails/CampayRail.js';
import { FakeRail } from './rails/FakeRail.js';
import type { MoneyRail } from './rails/MoneyRail.js';
import { runReconciliationJob } from './services/reconciliation.js';
import { runSavingsScheduler } from './services/savings.js';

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
          const baseReference = externalReference.replace(/-(COLLECT|PAYOUT)$/, '');
          await pool.query(
            `UPDATE transactions SET status = 'pending',
                    step = CASE WHEN kind = 'deposit' THEN 'collecting' ELSE step END,
                    updated_at = now()
              WHERE reference = $1 AND status = 'pending'`,
            [baseReference],
          );
        },
        lookupByExternalReference: async (externalReference) => {
          const match = externalReference.match(/^(TXN_[A-Za-z0-9]{10})(?:-(COLLECT|PAYOUT))?$/);
          if (!match) return null;
          const column = match[2] === 'COLLECT' ? 'collect_rail_reference'
            : match[2] === 'PAYOUT' ? 'payout_rail_reference' : 'rail_reference';
          const result = await pool.query<{ rail_reference: string | null }>(
            `SELECT COALESCE(${column}, rail_reference) AS rail_reference FROM transactions WHERE reference = $1`,
            [match[1]],
          );
          const railReference = result.rows[0]?.rail_reference;
          return railReference ? { railReference } : null;
        },
        expectedAmount: async (externalReference) => {
          const match = externalReference.match(/^(TXN_[A-Za-z0-9]{10})(?:-(COLLECT|PAYOUT))?$/);
          if (!match) return null;
          const result = await pool.query<{ amount_xaf: string; fee_xaf: string; kind: string }>(
            `SELECT amount_xaf::text, fee_xaf::text, kind FROM transactions WHERE reference = $1`,
            [match[1]],
          );
          const row = result.rows[0];
          if (!row) return null;
          return row.kind === 'momo_to_momo' && match[2] === 'COLLECT'
            ? BigInt(row.amount_xaf) + BigInt(row.fee_xaf)
            : BigInt(row.amount_xaf);
        },
      })
    : new FakeRail();
const app = createApp({ pool, config, logger, rail });
const reconciliationTask = cron.schedule('* * * * *', () => {
  void runReconciliationJob(pool, rail, logger).catch((error: unknown) => {
    logger.error({ errorName: error instanceof Error ? error.name : 'UnknownError' }, 'reconciliation job failed');
  });
});
const savingsTask = cron.schedule('*/5 * * * *', () => {
  void runSavingsScheduler(pool, logger).catch((error: unknown) => {
    logger.error({ errorName: error instanceof Error ? error.name : 'UnknownError' }, 'savings scheduler job failed');
  });
}, { timezone: 'Africa/Douala' });
const server = app.listen(config.PORT, () => {
  logger.info({ port: config.PORT }, 'API listening');
});

async function shutdown(signal: string): Promise<void> {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info({ signal }, 'shutting down API');
  reconciliationTask.stop();
  savingsTask.stop();
  const forceCloseTimer = setTimeout(() => {
    logger.error({ signal }, 'graceful shutdown timed out; closing active connections');
    server.closeAllConnections();
  }, 25_000);
  forceCloseTimer.unref();
  server.close(async (error) => {
    if (error) logger.error({ errorName: error.name, errorCode: 'code' in error ? error.code : undefined }, 'HTTP server close failed');
    clearTimeout(forceCloseTimer);
    try {
      await pool.end();
    } catch (poolError) {
      logger.error({ errorName: poolError instanceof Error ? poolError.name : 'UnknownError' }, 'database pool close failed');
      process.exitCode = 1;
    }
    if (error) process.exitCode = 1;
  });
}

let shuttingDown = false;
process.once('SIGINT', () => void shutdown('SIGINT'));
process.once('SIGTERM', () => void shutdown('SIGTERM'));

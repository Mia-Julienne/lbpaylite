import type { Logger } from 'pino';
import type { Pool } from 'pg';

import type { MoneyRail, MobileOperator } from '../rails/MoneyRail.js';
import { expirePendingDeposit } from './deposits.js';
import { loadTransfer, reconcileTransfer } from './transfers.js';
import { settleTransaction } from './settlement.js';

const RECONCILIATION_LOCK_KEY = 7_310_442_201n;

interface PendingTransaction {
  id: string;
  reference: string;
  kind: string;
  step: string | null;
  created_at: Date;
  updated_at: Date;
  rail_reference: string | null;
  counterparty_phone: string | null;
  network: MobileOperator | null;
  amount_xaf: string;
  fee_xaf: string;
}

export async function runReconciliationJob(pool: Pool, rail: MoneyRail, logger: Logger): Promise<boolean> {
  const client = await pool.connect();
  let locked = false;
  try {
    const lock = await client.query<{ locked: boolean }>(
      'SELECT pg_try_advisory_lock($1::bigint) AS locked',
      [RECONCILIATION_LOCK_KEY.toString()],
    );
    locked = lock.rows[0]?.locked === true;
    if (!locked) return false;

    const stale = await pool.query<PendingTransaction>(
      `SELECT id, reference, kind, step, created_at, updated_at, rail_reference,
              counterparty_phone, network, amount_xaf::text, fee_xaf::text
         FROM transactions
        WHERE created_at <= now() - interval '60 seconds'
          AND (status = 'pending' OR (kind = 'deposit' AND status = 'failed' AND error_code = 'DEPOSIT_EXPIRED'))
        ORDER BY created_at
        LIMIT 200`,
    );
    for (const transaction of stale.rows) {
      try {
        if (transaction.kind === 'deposit') {
          await reconcileDeposit(pool, rail, transaction);
        } else if (transaction.kind === 'momo_payout' || transaction.kind === 'withdrawal' || transaction.kind === 'momo_to_momo') {
          const current = await loadTransfer(pool, transaction.id);
          if (current) await reconcileTransfer(pool, rail, current);
        }
      } catch (error) {
        logger.error(
          { reference: transaction.reference, errorName: error instanceof Error ? error.name : 'UnknownError' },
          'transaction reconciliation failed',
        );
      }
    }

    const overduePayouts = await pool.query<{ reference: string }>(
      `SELECT reference FROM transactions
        WHERE status = 'pending' AND step = 'paying_out'
          AND updated_at <= now() - interval '15 minutes'
        ORDER BY updated_at`,
    );
    for (const transaction of overduePayouts.rows) {
      logger.error({ reference: transaction.reference }, 'MANUAL REVIEW NEEDED');
    }
    return true;
  } finally {
    if (locked) {
      await client.query('SELECT pg_advisory_unlock($1::bigint)', [RECONCILIATION_LOCK_KEY.toString()]).catch(() => undefined);
    }
    client.release();
  }
}

async function reconcileDeposit(pool: Pool, rail: MoneyRail, row: PendingTransaction): Promise<void> {
  let railReference = row.rail_reference;
  if (!railReference && rail.lookupByExternalReference) {
    const found = await rail.lookupByExternalReference(row.reference).catch(() => null);
    if (found) {
      railReference = found.railReference;
      await pool.query(
        `UPDATE transactions SET rail_reference = COALESCE(rail_reference, $2), updated_at = now()
          WHERE id = $1 AND status = 'pending'`,
        [row.id, railReference],
      );
    }
  }

  let railStatus: Awaited<ReturnType<MoneyRail['status']>> | undefined;
  if (railReference) {
    try {
      railStatus = await rail.status(railReference);
    } catch {
      railStatus = undefined;
    }
  }
  if (railStatus?.status === 'success' && railStatus.amount !== undefined) {
    await settleTransaction(pool, rail, {
      railReference: railReference!,
      externalReference: row.reference,
      status: 'success',
      amount: railStatus.amount,
      ...(railStatus.operator ? { operator: railStatus.operator } : {}),
    });
    return;
  }
  if (railStatus?.status === 'failed') {
    await settleTransaction(pool, rail, {
      railReference: railReference!,
      externalReference: row.reference,
      status: 'failed',
      amount: BigInt(row.amount_xaf),
      ...(railStatus.operator ? { operator: railStatus.operator } : {}),
    });
    return;
  }

  const isOverTenMinutes = Date.now() - new Date(row.created_at).getTime() >= 10 * 60_000;
  if (isOverTenMinutes && railStatus?.status !== 'success') await expirePendingDeposit(pool, row.id);
}

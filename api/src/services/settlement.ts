import type { Pool } from 'pg';

import type { MoneyRail, WebhookResult } from '../rails/MoneyRail.js';
import { markDepositFailed, settleDeposit } from './deposits.js';
import { handleTransferWebhook } from './transfers.js';

/** Dispatches a verified provider result to the same idempotent settlement paths used by polling. */
export async function settleTransaction(pool: Pool, _rail: MoneyRail, webhook: WebhookResult): Promise<void> {
  const deposit = await pool.query<{ id: string }>(
    `SELECT id FROM transactions WHERE reference = $1 AND kind = 'deposit'`,
    [webhook.externalReference],
  );
  if (!deposit.rows[0]) {
    await handleTransferWebhook(pool, webhook);
    return;
  }

  if (webhook.status === 'success') {
    await settleDeposit(pool, {
      transactionId: deposit.rows[0].id,
      railReference: webhook.railReference,
      amountXaf: webhook.amount,
      operator: webhook.operator,
    });
  } else if (webhook.status === 'failed') {
    await markDepositFailed(pool, deposit.rows[0].id, 'RAIL_FAILED');
  }
}

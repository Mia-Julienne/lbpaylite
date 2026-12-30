import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';
import { moneyRateLimit } from '../middleware/rate-limits.js';
import { RailPendingError, RailRejectedError, type MoneyRail } from '../rails/MoneyRail.js';
import { normalizeCameroonPhone } from '../rails/operator-prefixes.js';
import type { Request } from 'express';
import { createHash } from 'node:crypto';
import type { Logger } from 'pino';
import { loadTransfer, reconcileTransfer } from '../services/transfers.js';
import { settleTransaction } from '../services/settlement.js';
import { serializeTransfer } from './transfers.js';
import {
  calculateDepositFee,
  createPendingDeposit,
  expirePendingDeposit,
  markDepositFailed,
  saveCollectResult,
  settleDeposit,
  type DepositRow,
} from '../services/deposits.js';

const depositSchema = z.object({
  amount: z.number().int().safe().min(1_000).max(500_000),
  phone: z.string().trim().min(9).max(20),
  network: z.enum(['mtn', 'orange']).optional(),
});

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

function serialize(transaction: DepositRow) {
  const amount = BigInt(transaction.amount_xaf);
  const fee = BigInt(transaction.fee_xaf);
  return {
    id: transaction.id,
    reference: transaction.reference,
    status: transaction.status,
    step: transaction.step,
    amount_xaf: amount.toString(),
    fee_xaf: fee.toString(),
    credited_xaf: (amount - fee).toString(),
    ussdHint: transaction.ussd_hint,
    ...(transaction.error_code ? { error_code: transaction.error_code } : {}),
  };
}

async function readTransaction(pool: Pool, id: string, userId: string): Promise<DepositRow> {
  const result = await pool.query<DepositRow>(
    `SELECT id, reference, user_id, kind, status, step, amount_xaf::text, fee_xaf::text,
            network, rail_reference, error_code, ussd_hint, created_at
       FROM transactions WHERE id = $1 AND user_id = $2`,
    [id, userId],
  );
  const transaction = result.rows[0];
  if (!transaction) throw new ApiError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');
  return transaction;
}

export function createDepositsRouter(pool: Pool, config: AppConfig, rail: MoneyRail, logger?: Logger): Router {
  const router = Router();
  router.post(
    '/deposits',
    requireAuth(config),
    moneyRateLimit,
    asyncHandler(async (request, response) => {
      const key = request.get('Idempotency-Key')?.trim();
      if (!key) throw new ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Idempotency-Key is required.');
      const idempotencyKey = z.string().uuid().safeParse(key);
      if (!idempotencyKey.success) {
        throw new ApiError(400, 'IDEMPOTENCY_KEY_INVALID', 'Idempotency-Key must be a UUID.');
      }
      const input = depositSchema.parse(request.body);
      let phone: string;
      try {
        phone = normalizeCameroonPhone(input.phone);
      } catch {
        throw new ApiError(400, 'PHONE_INVALID', 'Phone must be a Cameroon number with 9 national digits.');
      }
      const operator = rail.detectNetwork(phone);
      if (!operator) throw new ApiError(400, 'NETWORK_UNSUPPORTED', 'This phone number is not on a supported network.');
      if (input.network && input.network !== operator) {
        throw new ApiError(400, 'NETWORK_MISMATCH', 'The selected network does not match the phone number prefix.');
      }

      const amountXaf = BigInt(input.amount);
      const feeXaf = calculateDepositFee(amountXaf);
      const created = await createPendingDeposit(pool, {
        userId: accessSubject(request),
        idempotencyKey: idempotencyKey.data.toLowerCase(),
        amountXaf,
        feeXaf,
        phone,
        network: operator,
      });
      if (!created.created) {
        response.status(200).json(serialize(created.transaction));
        return;
      }

      try {
        const collected = await rail.collect({
          amount: amountXaf,
          phone,
          description: 'LBPay Lite wallet deposit',
          externalReference: created.transaction.reference,
        });
        await saveCollectResult(pool, created.transaction.id, collected);
        const current = await readTransaction(pool, created.transaction.id, accessSubject(request));
        response.status(202).json(serialize(current));
      } catch (error) {
        if (error instanceof RailRejectedError) {
          await markDepositFailed(pool, created.transaction.id, error.errorCode);
          const failed = await readTransaction(pool, created.transaction.id, accessSubject(request));
          response.status(422).json(serialize(failed));
          return;
        }
        if (error instanceof RailPendingError) {
          const pending = await readTransaction(pool, created.transaction.id, accessSubject(request));
          response.status(202).json(serialize(pending));
          return;
        }
        throw error;
      }
    }),
  );

  router.get(
    '/transactions/:id',
    requireAuth(config),
    asyncHandler(async (request, response) => {
      const id = z.string().uuid().parse(request.params.id);
      const userId = accessSubject(request);
      let transaction = await readTransaction(pool, id, userId);
      if (transaction.kind !== 'deposit') {
        const transfer = await loadTransfer(pool, id);
        if (!transfer) throw new ApiError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');
        if (transfer.kind === 'momo_payout' || transfer.kind === 'withdrawal' || transfer.kind === 'momo_to_momo') {
          await reconcileTransfer(pool, rail, transfer);
        }
        const current = (await loadTransfer(pool, id)) ?? transfer;
        response.json(serializeTransfer(current));
        return;
      }

      const mayStillSettle = transaction.status === 'pending' ||
        (transaction.status === 'failed' && transaction.error_code === 'DEPOSIT_EXPIRED');
      if (mayStillSettle) {
        let railReference = transaction.rail_reference;
        if (!railReference && rail.lookupByExternalReference) {
          const found = await rail.lookupByExternalReference(transaction.reference).catch(() => null);
          railReference = found?.railReference ?? null;
          if (railReference) {
            await pool.query(
              `UPDATE transactions SET rail_reference = COALESCE(rail_reference, $2), updated_at = now()
                WHERE id = $1`,
              [transaction.id, railReference],
            );
          }
        }
        if (railReference) {
        let railStatus;
        try {
          railStatus = await rail.status(railReference);
        } catch {
          // A failed status lookup must not turn a pending deposit into a failed one.
          railStatus = undefined;
        }
        if (railStatus?.status === 'success' && railStatus.amount !== undefined) {
          await settleTransaction(pool, rail, {
            railReference,
            externalReference: transaction.reference,
            status: 'success',
            amount: railStatus.amount,
            ...(railStatus.operator ? { operator: railStatus.operator } : {}),
          });
        } else if (railStatus?.status === 'failed') {
          await markDepositFailed(pool, transaction.id, railStatus.errorCode ?? 'RAIL_FAILED');
        }
        }
        if (transaction.status === 'pending') await expirePendingDeposit(pool, id);
      } else if (transaction.status === 'pending') {
        await expirePendingDeposit(pool, id);
      }
      transaction = await readTransaction(pool, id, userId);
      response.json(serialize(transaction));
    }),
  );

  router.post(
    '/webhooks/campay',
    asyncHandler(async (request, response) => {
      z.record(z.string(), z.unknown()).parse(request.body);
      z.record(z.string(), z.union([z.string(), z.array(z.string())])).parse(request.query);
      const accepted = await verifyAndRecordWebhook(pool, rail, request);
      response.status(200).json({ received: true });
      if (accepted) {
        void settleRecordedWebhook(pool, rail, accepted).catch(async (error: unknown) => {
          logger?.error(
            { reference: accepted.webhook.externalReference, errorName: error instanceof Error ? error.name : 'UnknownError' },
            'Campay webhook settlement deferred to reconciliation',
          );
        });
      }
    }),
  );

  return router;
}

export async function processDepositWebhook(pool: Pool, rail: MoneyRail, request: Request): Promise<void> {
  const accepted = await verifyAndRecordWebhook(pool, rail, request);
  if (accepted) await settleRecordedWebhook(pool, rail, accepted);
}

interface AcceptedWebhook {
  eventId: string;
  webhook: Awaited<ReturnType<MoneyRail['verifyWebhook']>>;
}

async function verifyAndRecordWebhook(pool: Pool, rail: MoneyRail, request: Request): Promise<AcceptedWebhook | null> {
  let webhook: AcceptedWebhook['webhook'];
  try {
    webhook = await rail.verifyWebhook(request);
  } catch {
    throw new ApiError(401, 'WEBHOOK_INVALID', 'Webhook signature or transaction details are invalid.');
  }
  const eventId = createHash('sha256')
    .update(JSON.stringify([
      webhook.railReference,
      webhook.externalReference,
      webhook.status,
      webhook.amount.toString(),
      webhook.operator ?? null,
    ]))
    .digest('hex');
  const inserted = await pool.query<{ id: string }>(
    `INSERT INTO webhook_events (id) VALUES ($1)
     ON CONFLICT (id) DO NOTHING RETURNING id`,
    [eventId],
  );
  if (inserted.rows.length === 0) return null;
  return { eventId, webhook };
}

async function settleRecordedWebhook(pool: Pool, rail: MoneyRail, accepted: AcceptedWebhook): Promise<void> {
  try {
    await settleTransaction(pool, rail, accepted.webhook);
  } catch (error) {
    await pool.query('DELETE FROM webhook_events WHERE id = $1', [accepted.eventId]).catch(() => undefined);
    throw error;
  }
}

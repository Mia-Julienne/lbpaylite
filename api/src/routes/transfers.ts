import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';
import { moneyRateLimit } from '../middleware/rate-limits.js';
import { createRequirePin } from '../services/pin-verification.js';
import { normalizeCameroonPhone } from '../rails/operator-prefixes.js';
import type { MoneyRail } from '../rails/MoneyRail.js';
import {
  loadTransfer,
  mapTransferError,
  prepareTransfer,
  startTransferRailAction,
  type TransferInput,
  type TransferRow,
} from '../services/transfers.js';

const bodySchema = z.object({
  to: z.string().trim().min(1).max(80),
  amount: z.number().int().safe().min(1_000).max(500_000),
  pin: z.string().optional(),
  payWith: z.enum(['wallet', 'mtn', 'orange']),
  payerPhone: z.string().trim().min(9).max(20).optional(),
});

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function serializeTransfer(tx: TransferRow) {
  return {
    id: tx.id,
    reference: tx.reference,
    kind: tx.kind,
    status: tx.status,
    step: tx.step,
    amount_xaf: tx.amount_xaf,
    fee_xaf: tx.fee_xaf,
    network: tx.network,
    ussdHint: tx.ussd_hint,
    ...(tx.error_code ? { error_code: tx.error_code } : {}),
  };
}

export function createTransfersRouter(pool: Pool, config: AppConfig, rail: MoneyRail): Router {
  const router = Router();
  const requirePin = createRequirePin(pool);
  router.post(
    '/transfers',
    requireAuth(config),
    moneyRateLimit,
    asyncHandler(async (request, response) => {
      const input = bodySchema.parse(request.body);
      const idempotencyKey = request.get('Idempotency-Key')?.trim();
      if (!idempotencyKey || idempotencyKey.length > 128) {
        throw new ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Idempotency-Key is required.');
      }
      if (input.payWith === 'wallet') await requirePin(request);

      const recipientHandle = input.to.startsWith('@') ? input.to.slice(1).toLowerCase() : undefined;
      let recipientPhone: string | undefined;
      let recipientNetwork: 'mtn' | 'orange' | undefined;
      if (recipientHandle) {
        if (input.payWith !== 'wallet' || !/^[a-z0-9][a-z0-9-]{0,31}$/.test(recipientHandle)) {
          throw new ApiError(400, 'RECIPIENT_INVALID', 'A valid @handle is required for a wallet transfer.');
        }
      } else {
        try {
          recipientPhone = normalizeCameroonPhone(input.to);
        } catch {
          throw new ApiError(400, 'PHONE_INVALID', 'Phone must be a Cameroon number with 9 national digits.');
        }
        const detected = rail.detectNetwork(recipientPhone);
        if (detected) recipientNetwork = detected;
        if (input.payWith !== 'wallet' && !recipientNetwork) {
          throw new ApiError(400, 'NETWORK_UNSUPPORTED', 'The recipient network is not supported.');
        }
      }

      let payerPhone: string | undefined;
      if (input.payWith !== 'wallet') {
        if (!input.payerPhone) throw new ApiError(400, 'PAYER_PHONE_REQUIRED', 'payerPhone is required for MoMo to MoMo.');
        try {
          payerPhone = normalizeCameroonPhone(input.payerPhone);
        } catch {
          throw new ApiError(400, 'PHONE_INVALID', 'Payer phone must contain 237 followed by 9 digits.');
        }
        if (rail.detectNetwork(payerPhone) !== input.payWith) {
          throw new ApiError(400, 'PAYER_NETWORK_MISMATCH', 'payerPhone does not match payWith.');
        }
        if (recipientPhone === payerPhone) {
          throw new ApiError(400, 'SELF_TRANSFER', 'You cannot send money to yourself.');
        }
      }

      const transferInput: TransferInput = {
        userId: accessSubject(request),
        idempotencyKey,
        to: input.to,
        ...(recipientHandle ? { recipientHandle } : {}),
        ...(recipientPhone ? { recipientPhone } : {}),
        ...(recipientNetwork ? { recipientNetwork } : {}),
        amountXaf: BigInt(input.amount),
        payWith: input.payWith,
        ...(payerPhone ? { payerPhone } : {}),
      };
      let prepared;
      try {
        prepared = await prepareTransfer(pool, transferInput);
      } catch (error) {
        const mapped = mapTransferError(error);
        if (mapped) throw mapped;
        throw error;
      }

      if (prepared.created && prepared.transaction.status === 'pending') {
        await startTransferRailAction(pool, rail, prepared.transaction, transferInput);
      }
      const current = (await loadTransfer(pool, prepared.transaction.id)) ?? prepared.transaction;
      if (current.status === 'failed' && current.error_code === 'RAIL_UNAVAILABLE') {
        response.status(503).json({
          error: { code: 'RAIL_UNAVAILABLE', message: 'This network is temporarily unavailable. Try again later.' },
          transaction: serializeTransfer(current),
        });
        return;
      }
      const amount = BigInt(current.amount_xaf);
      const fee = BigInt(current.fee_xaf);
      response.status(current.status === 'pending' ? 202 : 200).json({
        ...serializeTransfer(current),
        total_xaf: (amount + fee).toString(),
      });
    }),
  );

  return router;
}

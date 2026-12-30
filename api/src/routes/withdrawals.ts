import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';
import { moneyRateLimit } from '../middleware/rate-limits.js';
import type { MoneyRail, MobileOperator } from '../rails/MoneyRail.js';
import { normalizeCameroonPhone } from '../rails/operator-prefixes.js';
import { createRequirePin } from '../services/pin-verification.js';
import { loadTransfer, mapTransferError, prepareTransfer, startTransferRailAction } from '../services/transfers.js';
import { serializeTransfer } from './transfers.js';

const withdrawalSchema = z.object({
  amount: z.number().int().safe().min(1_000).max(500_000),
  phone: z.string().trim().min(9).max(20),
  network: z.enum(['mtn', 'orange']),
  pin: z.string(),
});

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createWithdrawalsRouter(pool: Pool, config: AppConfig, rail: MoneyRail): Router {
  const router = Router();
  const requirePin = createRequirePin(pool);
  router.post('/withdrawals', requireAuth(config), moneyRateLimit, asyncHandler(async (request, response) => {
    const input = withdrawalSchema.parse(request.body);
    const idempotencyKey = request.get('Idempotency-Key')?.trim();
    if (!idempotencyKey || idempotencyKey.length > 128) {
      throw new ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Idempotency-Key is required.');
    }
    await requirePin(request);
    let phone: string;
    try {
      phone = normalizeCameroonPhone(input.phone);
    } catch {
      throw new ApiError(400, 'PHONE_INVALID', 'Phone must be a Cameroon number with 9 national digits.');
    }
    const detected = rail.detectNetwork(phone);
    const network: MobileOperator = input.network;
    if (!detected || detected !== network) {
      throw new ApiError(400, 'NETWORK_MISMATCH', 'The selected network does not match the phone number prefix.');
    }

    let prepared;
    try {
      prepared = await prepareTransfer(pool, {
        userId: accessSubject(request),
        idempotencyKey,
        to: phone,
        recipientPhone: phone,
        recipientNetwork: network,
        amountXaf: BigInt(input.amount),
        payWith: 'wallet',
        transactionKind: 'withdrawal',
      });
    } catch (error) {
      const mapped = mapTransferError(error);
      if (mapped) throw mapped;
      throw error;
    }

    if (prepared.transaction.kind !== 'withdrawal') {
      throw new ApiError(409, 'IDEMPOTENCY_KEY_CONFLICT', 'Idempotency-Key was already used for another operation.');
    }

    if (prepared.created && prepared.transaction.status === 'pending') {
      await startTransferRailAction(pool, rail, prepared.transaction);
    }
    const current = (await loadTransfer(pool, prepared.transaction.id)) ?? prepared.transaction;
    response.status(current.status === 'pending' ? 202 : 200).json({
      ...serializeTransfer(current),
      total_xaf: (BigInt(current.amount_xaf) + BigInt(current.fee_xaf)).toString(),
    });
  }));
  return router;
}

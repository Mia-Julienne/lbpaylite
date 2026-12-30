import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';
import { moneyRateLimit } from '../middleware/rate-limits.js';
import { createRequirePin } from '../services/pin-verification.js';
import {
  collectPot,
  createPot,
  depositIntoPot,
  getPot,
  getPotEvents,
  listPots,
  quitCostPreview,
  quitPot,
  updatePotAutoSave,
} from '../services/savings.js';

const createSchema = z.object({
  name: z.string().trim().min(1).max(80),
  goal_xaf: z.number().int().safe().positive(),
  rhythm: z.enum(['daily', 'weekly', 'monthly']),
  amount_xaf: z.number().int().safe().positive(),
  penalty_pct: z.number().int().min(1).max(25),
  auto_save: z.boolean().default(false),
});
const depositSchema = z.object({ amount: z.number().int().safe().positive(), pin: z.string() });
const pinSchema = z.object({ pin: z.string() });
const patchSchema = z.object({ auto_save: z.boolean() });

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

function requireIdempotencyKey(request: Parameters<RequestHandler>[0]): string {
  const key = request.get('Idempotency-Key')?.trim();
  if (!key || key.length > 128) {
    throw new ApiError(400, 'IDEMPOTENCY_KEY_REQUIRED', 'Idempotency-Key is required.');
  }
  return key;
}

function potIdFrom(request: Parameters<RequestHandler>[0]): string {
  return z.string().uuid().parse(request.params.id);
}

export function createSavingsRouter(pool: Pool, config: AppConfig): Router {
  const router = Router();
  const requirePin = createRequirePin(pool);
  const authenticated = requireAuth(config);

  router.post('/pots', authenticated, asyncHandler(async (request, response) => {
    const input = createSchema.parse(request.body);
    const pot = await createPot(pool, {
      userId: accessSubject(request),
      name: input.name,
      goalXaf: BigInt(input.goal_xaf),
      rhythm: input.rhythm,
      amountXaf: BigInt(input.amount_xaf),
      penaltyPct: input.penalty_pct,
      autoSave: input.auto_save,
    });
    response.status(201).json(pot);
  }));

  router.get('/pots', authenticated, asyncHandler(async (request, response) => {
    response.json({ pots: await listPots(pool, accessSubject(request)) });
  }));

  router.get('/pots/:id/quit-preview', authenticated, asyncHandler(async (request, response) => {
    response.json(await quitCostPreview(pool, accessSubject(request), potIdFrom(request)));
  }));

  router.get('/pots/:id', authenticated, asyncHandler(async (request, response) => {
    const userId = accessSubject(request);
    const id = potIdFrom(request);
    const pot = await getPot(pool, userId, id);
    if (!pot) throw new ApiError(404, 'POT_NOT_FOUND', 'Savings pot was not found.');
    response.json({ ...pot, events: await getPotEvents(pool, userId, id) });
  }));

  router.patch('/pots/:id', authenticated, asyncHandler(async (request, response) => {
    const input = patchSchema.parse(request.body);
    const pot = await updatePotAutoSave(pool, accessSubject(request), potIdFrom(request), input.auto_save);
    response.json(pot);
  }));

  router.post('/pots/:id/deposit', authenticated, moneyRateLimit, asyncHandler(async (request, response) => {
    const input = depositSchema.parse(request.body);
    const potId = potIdFrom(request);
    const idempotencyKey = requireIdempotencyKey(request);
    await requirePin(request);
    const result = await depositIntoPot(pool, {
      userId: accessSubject(request),
      potId,
      idempotencyKey,
      amountXaf: BigInt(input.amount),
    });
    response.status(200).json(result);
  }));

  router.post('/pots/:id/collect', authenticated, moneyRateLimit, asyncHandler(async (request, response) => {
    pinSchema.parse(request.body);
    const potId = potIdFrom(request);
    const idempotencyKey = requireIdempotencyKey(request);
    await requirePin(request);
    const result = await collectPot(pool, {
      userId: accessSubject(request),
      potId,
      idempotencyKey,
    });
    response.status(200).json(result);
  }));

  router.post('/pots/:id/quit', authenticated, moneyRateLimit, asyncHandler(async (request, response) => {
    pinSchema.parse(request.body);
    const potId = potIdFrom(request);
    const idempotencyKey = requireIdempotencyKey(request);
    await requirePin(request);
    const result = await quitPot(pool, {
      userId: accessSubject(request),
      potId,
      idempotencyKey,
    });
    response.status(200).json(result);
  }));

  return router;
}

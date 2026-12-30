import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';
import {
  getCurrentPayLink,
  getSyncChanges,
  getWalletBalance,
  parseSyncCursor,
  processSyncOps,
  validateSyncOps,
  type SyncOp,
} from '../services/sync.js';

const syncRequestSchema = z.object({
  cursor: z.union([z.number().int().safe().nonnegative(), z.string()]),
  ops: z.array(z.object({
    client_op_id: z.string().optional(),
    kind: z.string().min(1),
    payload: z.unknown().optional(),
  })).max(200).default([]),
}).strict();

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createSyncRouter(pool: Pool, config: AppConfig): Router {
  const router = Router();
  const authenticated = requireAuth(config);

  router.post('/sync', authenticated, asyncHandler(async (request, response) => {
    const input = syncRequestSchema.parse(request.body);
    const cursor = parseSyncCursor(input.cursor);
    const ops = validateSyncOps(input.ops as SyncOp[]);
    const userId = accessSubject(request);
    const opResults = await processSyncOps(pool, userId, ops);
    const sync = await getSyncChanges(pool, userId, cursor);
    response.json({ ...sync, op_results: opResults });
  }));

  router.get('/balance', authenticated, asyncHandler(async (request, response) => {
    response.json(await getWalletBalance(pool, accessSubject(request)));
  }));

  router.get('/pay-link', authenticated, asyncHandler(async (request, response) => {
    response.json(await getCurrentPayLink(pool, accessSubject(request)));
  }));

  return router;
}

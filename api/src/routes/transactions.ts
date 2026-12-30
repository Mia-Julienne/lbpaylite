import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createTransactionsRouter(pool: Pool, config: AppConfig): Router {
  const router = Router();
  router.get('/transactions', requireAuth(config), asyncHandler(async (request, response) => {
    const limit = z.coerce.number().int().min(1).max(100).default(30).parse(request.query.limit);
    const result = await pool.query(
      `SELECT id, reference, kind, status, step, amount_xaf::text, fee_xaf::text,
              counterparty, network, created_at, server_seq::text
         FROM transactions WHERE user_id = $1
        ORDER BY server_seq DESC LIMIT $2`,
      [accessSubject(request), limit],
    );
    response.json({ transactions: result.rows });
  }));
  return router;
}

import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { requireAuth } from '../middleware/require-auth.js';
import type { MoneyRail } from '../rails/MoneyRail.js';
import { normalizeCameroonPhone } from '../rails/operator-prefixes.js';

const querySchema = z.object({ to: z.string().trim().min(1).max(80) });

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createRecipientsRouter(pool: Pool, config: AppConfig, rail: MoneyRail): Router {
  const router = Router();
  router.get('/recipients/lookup', requireAuth(config), asyncHandler(async (request, response) => {
    const { to } = querySchema.parse(request.query);
    if (to.startsWith('@')) {
      const handle = to.slice(1).toLowerCase();
      const user = await pool.query<{ id: string; handle: string }>(
        'SELECT id, handle FROM users WHERE handle = $1',
        [handle],
      );
      response.json({ type: user.rows[0] ? 'wallet' : 'unknown', network: 'wallet' });
      return;
    }

    let phone: string;
    try {
      phone = normalizeCameroonPhone(to);
    } catch {
      response.json({ type: 'invalid', network: null });
      return;
    }
    const user = await pool.query<{ id: string }>('SELECT id FROM users WHERE phone = $1', [phone]);
    if (user.rows[0]) {
      response.json({ type: 'wallet', network: 'wallet' });
      return;
    }
    const network = rail.detectNetwork(phone);
    response.json({ type: network ? 'momo' : 'unsupported', network });
  }));
  return router;
}

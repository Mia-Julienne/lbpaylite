import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { requireAuth } from '../middleware/require-auth.js';
import { createRequirePin } from '../services/pin-verification.js';
import { hashPin } from '../security/pin-hash.js';
import { accessSubject } from '../middleware/require-auth.js';

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createPinRouter(pool: Pool, config: AppConfig): Router {
  const router = Router();
  const requirePin = createRequirePin(pool);

  router.post(
    '/verify',
    requireAuth(config),
    asyncHandler(async (request, response) => {
      z.object({ pin: z.string().regex(/^\d{4}$/) }).strict().parse(request.body);
      await requirePin(request);
      response.json({ verified: true });
    }),
  );

  router.post(
    '/change',
    requireAuth(config),
    asyncHandler(async (request, response) => {
      const input = z.object({ current_pin: z.string().regex(/^\d{4}$/), new_pin: z.string().regex(/^\d{4}$/) }).strict().parse(request.body);
      request.body = { pin: input.current_pin };
      await requirePin(request);
      const encodedHash = await hashPin(input.new_pin);
      await pool.query(
        `UPDATE users SET pin_hash = $2, pin_failed_count = 0, pin_locked_until = NULL WHERE id = $1`,
        [accessSubject(request), encodedHash],
      );
      response.json({ pin_changed: true });
    }),
  );

  return router;
}

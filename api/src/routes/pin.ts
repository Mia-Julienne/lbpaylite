import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';
import { z } from 'zod';

import type { AppConfig } from '../config.js';
import { requireAuth } from '../middleware/require-auth.js';
import { createRequirePin } from '../services/pin-verification.js';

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

  return router;
}

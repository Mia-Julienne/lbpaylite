import { Router, type RequestHandler } from 'express';
import type { Pool } from 'pg';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';
import { accessSubject, requireAuth } from '../middleware/require-auth.js';

interface ProfileRow {
  id: string;
  email: string;
  phone: string;
  handle: string;
  display_name: string | null;
  kyc_level: number;
  pin_set: boolean;
  created_at: Date;
}

function asyncHandler(handler: RequestHandler): RequestHandler {
  return (request, response, next) => {
    Promise.resolve(handler(request, response, next)).catch(next);
  };
}

export function createMeRouter(pool: Pool, config: AppConfig): Router {
  const router = Router();
  router.use(requireAuth(config));
  router.get(
    '/',
    asyncHandler(async (request, response) => {
      const result = await pool.query<ProfileRow>(
        `SELECT id, email, phone, handle, display_name, kyc_level, created_at,
                pin_hash IS NOT NULL AS pin_set
           FROM users
          WHERE id = $1`,
        [accessSubject(request)],
      );
      const user = result.rows[0];
      if (!user) throw new ApiError(404, 'USER_NOT_FOUND', 'User not found.');

      response.json({
        profile: {
          id: user.id,
          email: user.email,
          phone: user.phone,
          handle: user.handle,
          display_name: user.display_name,
          created_at: user.created_at,
        },
        kyc_level: user.kyc_level,
        pin_set: user.pin_set,
        daily_out_limit: user.kyc_level === 0 ? '500000' : null,
        mode: paymentMode(config),
      });
    }),
  );
  return router;
}

export function paymentMode(
  config: Pick<AppConfig, 'RAIL' | 'CAMPAY_BASE_URL'>,
): 'sandbox' | 'live' {
  return config.RAIL === 'campay' &&
      !config.CAMPAY_BASE_URL?.toLowerCase().includes('demo.campay.net')
    ? 'live'
    : 'sandbox';
}

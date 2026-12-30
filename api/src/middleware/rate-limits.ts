import { rateLimit } from 'express-rate-limit';

import { accessSubject } from './require-auth.js';

function rateLimitHandler(_request: unknown, response: { status: (code: number) => { json: (body: unknown) => void } }): void {
  response.status(429).json({
    error: { code: 'RATE_LIMITED', message: 'Too many requests. Please wait and try again.' },
  });
}

export const loginRateLimit = rateLimit({
  windowMs: 60_000,
  limit: 10,
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  handler: rateLimitHandler,
});

export const moneyRateLimit = rateLimit({
  windowMs: 60_000,
  limit: 20,
  keyGenerator: (request) => accessSubject(request),
  standardHeaders: 'draft-8',
  legacyHeaders: false,
  handler: rateLimitHandler,
});

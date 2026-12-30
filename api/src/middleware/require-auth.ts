import type { RequestHandler } from 'express';
import jwt, { type JwtPayload } from 'jsonwebtoken';

import type { AppConfig } from '../config.js';
import { ApiError } from '../errors.js';

type TokenScope = 'access' | 'signup';

export function requireAuth(config: Pick<AppConfig, 'JWT_SECRET'>, scope: TokenScope = 'access'): RequestHandler {
  return (request, _response, next) => {
    const header = request.get('authorization');
    const match = header?.match(/^Bearer\s+(.+)$/i);
    if (!match) {
      next(new ApiError(401, 'AUTH_REQUIRED', 'Authentication is required.'));
      return;
    }

    try {
      const payload = jwt.verify(match[1]!, config.JWT_SECRET, { algorithms: ['HS256'] });
      if (typeof payload === 'string' || payload.scope !== scope || !payload.sub) {
        throw new Error('Token scope mismatch.');
      }
      request.auth = { userId: payload.sub, scope };
      next();
    } catch {
      next(new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.'));
    }
  };
}

export function signupSubject(request: Express.Request): string {
  if (!request.auth || request.auth.scope !== 'signup') {
    throw new ApiError(401, 'SIGNUP_TOKEN_REQUIRED', 'A valid signup token is required.');
  }
  return request.auth.userId;
}

export function accessSubject(request: Express.Request): string {
  if (!request.auth || request.auth.scope !== 'access') {
    throw new ApiError(401, 'AUTH_REQUIRED', 'Authentication is required.');
  }
  return request.auth.userId;
}

export function tokenSubject(payload: string | JwtPayload): string | undefined {
  return typeof payload === 'string' ? undefined : payload.sub;
}

import { randomUUID } from 'node:crypto';
import express, { type Express } from 'express';
import helmet from 'helmet';
import type { Pool } from 'pg';
import type { Logger } from 'pino';

import type { AppConfig } from './config.js';
import { createErrorHandler } from './errors.js';
import { createAuthRouter } from './routes/auth.js';
import { createMeRouter } from './routes/me.js';
import { createPinRouter } from './routes/pin.js';
import { createDepositsRouter } from './routes/deposits.js';
import { createTransfersRouter } from './routes/transfers.js';
import { createWithdrawalsRouter } from './routes/withdrawals.js';
import { createSavingsRouter } from './routes/savings.js';
import { createTransactionsRouter } from './routes/transactions.js';
import { createSyncRouter } from './routes/sync.js';
import { createRecipientsRouter } from './routes/recipients.js';
import type { MoneyRail } from './rails/MoneyRail.js';

export function createApp(dependencies: {
  pool: Pool;
  config: AppConfig;
  logger: Logger;
  rail: MoneyRail;
}): Express {
  const app = express();

  app.disable('x-powered-by');
  // Render terminates TLS at its proxy. Trust the first proxy hop so req.secure
  // reflects the original client connection and rate limits see the client IP.
  app.set('trust proxy', 1);
  app.use(helmet());
  if (process.env.NODE_ENV !== 'production') {
    const localPreviewOrigins = new Set([
      'http://localhost:8080',
      'http://127.0.0.1:8080',
    ]);
    app.use((request, response, next) => {
      const origin = request.get('Origin');
      if (!origin || !localPreviewOrigins.has(origin)) {
        next();
        return;
      }
      response.setHeader('Access-Control-Allow-Origin', origin);
      response.setHeader('Vary', 'Origin');
      response.setHeader('Access-Control-Allow-Methods', 'GET, POST, PATCH, OPTIONS');
      response.setHeader(
        'Access-Control-Allow-Headers',
        'Accept, Authorization, Content-Type, Idempotency-Key',
      );
      if (request.method === 'OPTIONS') {
        response.status(204).end();
        return;
      }
      next();
    });
  }
  app.use((request, response, next) => {
    const requestId = randomUUID();
    response.setHeader('X-Request-Id', requestId);
    response.locals.requestId = requestId;
    next();
  });
  app.use((request, response, next) => {
    if (process.env.NODE_ENV === 'production' && request.path !== '/health' && !request.secure) {
      response.status(426).json({
        error: { code: 'HTTPS_REQUIRED', message: 'Use HTTPS to connect to this service.' },
      });
      return;
    }
    next();
  });
  app.use(express.json({ limit: '10kb' }));
  app.use((request, response, next) => {
    const started = process.hrtime.bigint();
    response.once('finish', () => {
      dependencies.logger.info(
        {
          requestId: response.locals.requestId,
          method: request.method,
          path: request.path,
          statusCode: response.statusCode,
          durationMs: Number(process.hrtime.bigint() - started) / 1_000_000,
        },
        'request completed',
      );
    });
    next();
  });

  app.use('/v1/auth', createAuthRouter(dependencies.pool, dependencies.config));
  app.use('/v1/pin', createPinRouter(dependencies.pool, dependencies.config));
  app.use('/v1/me', createMeRouter(dependencies.pool, dependencies.config));
  app.use('/v1', createTransfersRouter(dependencies.pool, dependencies.config, dependencies.rail));
  app.use('/v1', createWithdrawalsRouter(dependencies.pool, dependencies.config, dependencies.rail));
  app.use('/v1', createSavingsRouter(dependencies.pool, dependencies.config));
  app.use('/v1', createTransactionsRouter(dependencies.pool, dependencies.config));
  app.use('/v1', createSyncRouter(dependencies.pool, dependencies.config));
  app.use('/v1', createRecipientsRouter(dependencies.pool, dependencies.config, dependencies.rail));
  app.use('/v1', createDepositsRouter(dependencies.pool, dependencies.config, dependencies.rail, dependencies.logger));

  app.get('/health', async (_request, response, next) => {
    try {
      await dependencies.pool.query('SELECT 1');
      response.status(200).json({ status: 'ok' });
    } catch (error) {
      next(error);
    }
  });

  app.use((_request, response) => {
    response.status(404).json({
      error: { code: 'NOT_FOUND', message: 'Route not found.' },
    });
  });
  app.use(createErrorHandler(dependencies.logger));
  return app;
}

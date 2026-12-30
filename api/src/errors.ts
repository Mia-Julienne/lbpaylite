import type { ErrorRequestHandler } from 'express';
import type { Logger } from 'pino';
import { ZodError } from 'zod';

export class ApiError extends Error {
  constructor(
    public readonly status: number,
    public readonly code: string,
    message: string,
    public readonly details?: Record<string, unknown>,
  ) {
    super(message);
    this.name = 'ApiError';
  }
}

export function createErrorHandler(logger: Logger): ErrorRequestHandler {
  return (error, _request, response, _next) => {
    if (error && typeof error === 'object' && 'status' in error && (error as { status?: unknown }).status === 413) {
      response.status(413).json({
        error: { code: 'BODY_TOO_LARGE', message: 'Request body must be 10 KB or smaller.' },
      });
      return;
    }
    if (error instanceof ApiError) {
      response.status(error.status).json({
        error: {
          code: error.code,
          message: error.message,
          ...(error.details ? { details: error.details } : {}),
        },
      });
      return;
    }

    if (error instanceof ZodError) {
      response.status(400).json({
        error: { code: 'VALIDATION_ERROR', message: 'Request validation failed.' },
      });
      return;
    }

    if (error instanceof SyntaxError && 'body' in error) {
      response.status(400).json({
        error: { code: 'INVALID_JSON', message: 'Request body must be valid JSON.' },
      });
      return;
    }

    logger.error(
      {
        requestId: response.locals.requestId,
        errorName: error instanceof Error ? error.name : 'UnknownError',
        errorCode:
          error && typeof error === 'object' && 'code' in error
            ? String((error as { code: unknown }).code)
            : undefined,
      },
      'request failed',
    );
    response.status(500).json({
      error: { code: 'INTERNAL_ERROR', message: 'An unexpected error occurred.' },
    });
  };
}

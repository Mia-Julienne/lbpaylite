import pino from 'pino';

export const logger = pino({
  level: process.env.LOG_LEVEL ?? 'info',
  redact: {
    paths: [
      'pin',
      'password',
      'token',
      'authorization',
      '*.pin',
      '*.password',
      '*.token',
      '*.authorization',
      'req.headers.authorization',
      'req.body.pin',
      'req.body.password',
      'req.body.token',
      'res.headers.authorization',
    ],
    censor: '[REDACTED]',
  },
});

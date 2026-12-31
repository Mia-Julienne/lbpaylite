import { once } from 'node:events';
import { createServer, type Server } from 'node:http';

import express from 'express';
import jwt from 'jsonwebtoken';
import type { Pool } from 'pg';
import { afterAll, beforeAll, describe, expect, test, vi } from 'vitest';

import { loadConfig } from '../config.js';
import { createMeRouter, paymentMode } from './me.js';

describe('GET /v1/me', () => {
  test('reports live mode only for Campay outside its demo URL', () => {
    expect(paymentMode({ RAIL: 'campay', CAMPAY_BASE_URL: 'https://campay.net/api' })).toBe('live');
    expect(paymentMode({ RAIL: 'campay', CAMPAY_BASE_URL: 'https://demo.campay.net/api' })).toBe('sandbox');
    expect(paymentMode({ RAIL: 'fake', CAMPAY_BASE_URL: 'https://campay.net/api' })).toBe('sandbox');
  });
  const secret = 'profile-route-test-secret-that-is-long-enough';
  const createdAt = new Date('2026-12-31T12:30:00.000Z');
  const query = vi.fn(async () => ({
    rows: [{
      id: 'user-1',
      email: 'emma@example.test',
      phone: '237681234567',
      handle: 'emma',
      display_name: 'Emma Julienne',
      kyc_level: 2,
      pin_set: true,
      created_at: createdAt,
    }],
  }));
  const pool = { query } as unknown as Pool;
  const config = loadConfig({
    DATABASE_URL: 'postgres://localhost/lbpay_test',
    JWT_SECRET: secret,
  });
  const server: Server = createServer(
    express().use('/v1/me', createMeRouter(pool, config)),
  );
  let baseUrl = '';

  beforeAll(async () => {
    server.listen(0, '127.0.0.1');
    await once(server, 'listening');
    const address = server.address();
    if (!address || typeof address === 'string') throw new Error('Test server did not bind.');
    baseUrl = `http://127.0.0.1:${address.port}`;
  });

  afterAll(async () => {
    await new Promise<void>((resolve, reject) => {
      server.close((error) => (error ? reject(error) : resolve()));
    });
  });

  test('returns every locally cached account detail and verification level', async () => {
    const token = jwt.sign({ scope: 'access' }, secret, {
      algorithm: 'HS256',
      subject: 'user-1',
      expiresIn: '1m',
    });
    const response = await fetch(`${baseUrl}/v1/me`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    expect(response.status).toBe(200);
    expect(await response.json()).toEqual({
      profile: {
        id: 'user-1',
        email: 'emma@example.test',
        phone: '237681234567',
        handle: 'emma',
        display_name: 'Emma Julienne',
        created_at: createdAt.toISOString(),
      },
      kyc_level: 2,
      pin_set: true,
      daily_out_limit: null,
      mode: 'sandbox',
    });
    expect(query).toHaveBeenCalledOnce();
  });
});

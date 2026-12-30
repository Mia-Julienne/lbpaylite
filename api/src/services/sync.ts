import { createHash, randomUUID } from 'node:crypto';
import type { Pool } from 'pg';
import { z } from 'zod';

import { ApiError } from '../errors.js';

const createPayLinkPayload = z.object({
  title: z.string().trim().min(1).max(100).optional(),
  amount_xaf: z.number().int().safe().positive().optional(),
}).strict();

export interface SyncOp {
  client_op_id?: string;
  kind: string;
  payload?: unknown;
}

export interface ValidatedPayLinkOp {
  client_op_id: string;
  kind: 'create_pay_link';
  payload: z.infer<typeof createPayLinkPayload>;
}

export interface PayLinkRow {
  id: string | null;
  user_id?: string;
  url: string;
  title: string | null;
  amount_xaf: string | null;
  sync_state: 'pending' | 'synced' | 'failed';
  created_at: Date | null;
  server_seq: string;
}

export interface SyncChange {
  type: 'balance' | 'transaction' | 'pay_link' | 'savings_pot' | 'pot_event';
  server_seq: string;
  data: Record<string, unknown>;
}

export interface SyncChanges {
  cursor: string;
  has_more: boolean;
  changes: {
    balance: Array<Record<string, unknown>>;
    transactions: Array<Record<string, unknown>>;
    pay_links: Array<Record<string, unknown>>;
    savings_pots: Array<Record<string, unknown>>;
    pot_events: Array<Record<string, unknown>>;
  };
}

const onlineOnlyKinds = new Set([
  'deposit', 'transfer', 'withdrawal', 'pot_money_movement', 'pot_money_move',
  'pot_deposit', 'pot_collect', 'pot_quit', 'pot_penalty', 'pot_transfer', 'pot_withdraw',
  'savings_deposit', 'savings_collect', 'savings_quit', 'momo_payout', 'momo_to_momo',
]);

export function validateSyncOps(ops: readonly SyncOp[]): ValidatedPayLinkOp[] {
  const validated: ValidatedPayLinkOp[] = [];
  for (const op of ops) {
    const kind = op.kind.trim().toLowerCase().replace(/[\s-]+/g, '_');
    if (onlineOnlyKinds.has(kind)) {
      throw new ApiError(400, 'ONLINE_ONLY', 'Financial operations must use their online endpoint with an Idempotency-Key.');
    }
    if (kind === 'set_pot_autosave') {
      throw new ApiError(400, 'OP_NOT_SUPPORTED', 'Savings auto-save changes must be sent while online.');
    }
    if (kind !== 'create_pay_link') {
      throw new ApiError(400, 'OP_NOT_SUPPORTED', 'This operation cannot be queued for sync.');
    }
    if (!op.client_op_id || !z.string().uuid().safeParse(op.client_op_id).success) {
      throw new ApiError(400, 'SYNC_OP_ID_INVALID', 'client_op_id must be a UUID.');
    }
    const payload = createPayLinkPayload.safeParse(op.payload ?? {});
    if (!payload.success) throw new ApiError(400, 'SYNC_OP_INVALID', 'The pay-link operation payload is invalid.');
    validated.push({ client_op_id: op.client_op_id, kind: 'create_pay_link', payload: payload.data });
  }
  return validated;
}

export async function processSyncOps(pool: Pool, userId: string, ops: readonly ValidatedPayLinkOp[]): Promise<Array<Record<string, unknown>>> {
  const results: Array<Record<string, unknown>> = [];
  for (const op of ops) results.push(await processCreatePayLink(pool, userId, op));
  return results;
}

async function processCreatePayLink(
  pool: Pool,
  userId: string,
  op: ValidatedPayLinkOp,
): Promise<Record<string, unknown>> {
  const client = await pool.connect();
  const requestHash = createHash('sha256').update(JSON.stringify({ kind: op.kind, payload: op.payload })).digest('hex');
  try {
    await client.query('BEGIN');
    const user = await client.query<{ handle: string }>('SELECT handle FROM users WHERE id = $1 FOR UPDATE', [userId]);
    if (!user.rows[0]) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
    const previous = await client.query<{ request_hash: string; result: Record<string, unknown> }>(
      `SELECT request_hash, result FROM sync_ops WHERE user_id = $1 AND client_op_id = $2 FOR UPDATE`,
      [userId, op.client_op_id],
    );
    if (previous.rows[0]) {
      if (previous.rows[0].request_hash !== requestHash) {
        throw new ApiError(409, 'SYNC_OP_CONFLICT', 'client_op_id was already used with a different operation.');
      }
      await client.query('COMMIT');
      return previous.rows[0].result;
    }

    const inserted = await client.query<PayLinkRow>(
      `INSERT INTO pay_links (id, user_id, url, title, amount_xaf, sync_state)
       VALUES ($1, $2, $3, $4, $5::bigint, 'synced')
       RETURNING id, url, title, amount_xaf::text, sync_state, created_at, server_seq::text`,
      [
        randomUUID(),
        userId,
        `https://lbpay.cm/@${user.rows[0].handle}`,
        op.payload.title ?? null,
        op.payload.amount_xaf?.toString() ?? null,
      ],
    );
    const payLink = inserted.rows[0];
    if (!payLink) throw new Error('Could not create pay link.');
    const result = { client_op_id: op.client_op_id, kind: op.kind, pay_link: payLink };
    await client.query(
      `INSERT INTO sync_ops (user_id, client_op_id, kind, request_hash, result)
       VALUES ($1, $2, $3, $4, $5::jsonb)`,
      [userId, op.client_op_id, op.kind, requestHash, JSON.stringify(result)],
    );
    await client.query('COMMIT');
    return result;
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

export async function getSyncChanges(pool: Pool, userId: string, cursor: bigint): Promise<SyncChanges> {
  const result = await pool.query<{ type: SyncChange['type']; server_seq: string; data: Record<string, unknown> }>(
    `WITH changes AS (
       SELECT 'balance'::text AS type, a.server_seq,
              jsonb_build_object('balance_xaf', a.balance_xaf::text,
                                 'as_of', a.updated_at,
                                 'server_seq', a.server_seq::text) AS data
         FROM accounts a
        WHERE a.owner_user_id = $2 AND a.kind = 'wallet' AND a.server_seq > $1::bigint
       UNION ALL
       SELECT 'transaction', t.server_seq,
              jsonb_build_object('id', t.id, 'reference', t.reference, 'kind', t.kind,
                'status', t.status, 'step', t.step, 'amount_xaf', t.amount_xaf::text,
                'fee_xaf', t.fee_xaf::text, 'counterparty', t.counterparty,
                'counterparty_phone', t.counterparty_phone, 'network', t.network,
                'created_at', t.created_at, 'server_seq', t.server_seq::text)
         FROM transactions t WHERE t.user_id = $2 AND t.server_seq > $1::bigint
       UNION ALL
       SELECT 'pay_link', pl.server_seq,
              jsonb_build_object('id', pl.id, 'url', pl.url, 'title', pl.title,
                'amount_xaf', pl.amount_xaf::text, 'sync_state', pl.sync_state,
                'created_at', pl.created_at, 'server_seq', pl.server_seq::text)
         FROM pay_links pl WHERE pl.user_id = $2 AND pl.server_seq > $1::bigint
       UNION ALL
       SELECT 'savings_pot', GREATEST(p.server_seq, a.server_seq),
              jsonb_build_object('id', p.id, 'name', p.name, 'goal_xaf', p.goal_xaf::text,
                'rhythm', p.rhythm, 'amount_xaf', p.amount_xaf::text, 'penalty_pct', p.penalty_pct,
                'auto_save', p.auto_save, 'next_due_at', p.next_due_at, 'streak', p.streak,
                'best_streak', p.best_streak, 'status', p.status, 'balance_xaf', a.balance_xaf::text,
                'created_at', p.created_at, 'server_seq', GREATEST(p.server_seq, a.server_seq)::text)
         FROM savings_pots p JOIN accounts a ON a.id = p.account_id
        WHERE p.user_id = $2 AND GREATEST(p.server_seq, a.server_seq) > $1::bigint
       UNION ALL
       SELECT 'pot_event', e.server_seq,
              jsonb_build_object('id', e.id, 'pot_id', e.pot_id, 'type', e.type,
                'amount_xaf', e.amount_xaf::text, 'transaction_id', e.transaction_id,
                'created_at', e.created_at, 'server_seq', e.server_seq::text)
         FROM pot_events e JOIN savings_pots p ON p.id = e.pot_id
        WHERE p.user_id = $2 AND e.server_seq > $1::bigint
     )
     SELECT type, server_seq::text, data FROM changes ORDER BY server_seq LIMIT 201`,
    [cursor.toString(), userId],
  );
  const hasMore = result.rows.length > 200;
  const page = result.rows.slice(0, 200);
  const changes: SyncChanges['changes'] = {
    balance: [],
    transactions: [],
    pay_links: [],
    savings_pots: [],
    pot_events: [],
  };
  for (const change of page) {
    const key = change.type === 'transaction' ? 'transactions'
      : change.type === 'pay_link' ? 'pay_links'
        : change.type === 'savings_pot' ? 'savings_pots'
          : change.type === 'pot_event' ? 'pot_events' : 'balance';
    changes[key].push(change.data);
  }
  return {
    cursor: page.length ? page[page.length - 1]!.server_seq : cursor.toString(),
    has_more: hasMore,
    changes,
  };
}

export async function getWalletBalance(pool: Pool, userId: string): Promise<{ balance_xaf: string; as_of: Date; server_seq: string }> {
  const result = await pool.query<{ balance_xaf: string; as_of: Date; server_seq: string }>(
    `SELECT balance_xaf::text, updated_at AS as_of, server_seq::text
       FROM accounts WHERE owner_user_id = $1 AND kind = 'wallet'`,
    [userId],
  );
  if (!result.rows[0]) throw new ApiError(404, 'WALLET_NOT_FOUND', 'Wallet account was not found.');
  return result.rows[0];
}

export async function getCurrentPayLink(pool: Pool, userId: string): Promise<PayLinkRow> {
  const existing = await pool.query<PayLinkRow>(
    `SELECT id, user_id, url, title, amount_xaf::text, sync_state, created_at, server_seq::text
       FROM pay_links WHERE user_id = $1 ORDER BY server_seq DESC LIMIT 1`,
    [userId],
  );
  if (existing.rows[0]) return existing.rows[0];
  const user = await pool.query<{ handle: string }>('SELECT handle FROM users WHERE id = $1', [userId]);
  const handle = user.rows[0]?.handle;
  if (!handle) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
  return {
    id: null,
    user_id: userId,
    url: `https://lbpay.cm/@${handle}`,
    title: null,
    amount_xaf: null,
    sync_state: 'synced',
    created_at: null,
    server_seq: '0',
  };
}

export function parseSyncCursor(cursor: unknown): bigint {
  if (typeof cursor === 'number' && Number.isSafeInteger(cursor) && cursor >= 0) return BigInt(cursor);
  if (typeof cursor === 'string' && /^\d{1,19}$/.test(cursor)) {
    const parsed = BigInt(cursor);
    if (parsed <= 9_223_372_036_854_775_807n) return parsed;
  }
  throw new ApiError(400, 'CURSOR_INVALID', 'cursor must be a non-negative integer.');
}

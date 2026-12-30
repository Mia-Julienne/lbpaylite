import { randomUUID } from 'node:crypto';
import type { Pool, PoolClient } from 'pg';

import { postEntries } from '../ledger/post-entries.js';
import type { MobileOperator } from '../rails/MoneyRail.js';

export const MIN_DEPOSIT_XAF = 1_000n;
export const MAX_DEPOSIT_XAF = 500_000n;
export const DEPOSIT_FEE_BPS = 160n;
export const DEPOSIT_FEE_DIVISOR = 10_000n;

export interface DepositRow {
  id: string;
  reference: string;
  user_id: string;
  kind: string;
  status: 'pending' | 'success' | 'failed';
  step: string | null;
  amount_xaf: string;
  fee_xaf: string;
  network: MobileOperator | null;
  rail_reference: string | null;
  error_code: string | null;
  ussd_hint: string | null;
  created_at: Date;
}

export function calculateDepositFee(amountXaf: bigint): bigint {
  if (amountXaf < MIN_DEPOSIT_XAF || amountXaf > MAX_DEPOSIT_XAF) {
    throw new RangeError('Deposit amount must be between 1,000 and 500,000 XAF.');
  }
  return (amountXaf * DEPOSIT_FEE_BPS + DEPOSIT_FEE_DIVISOR - 1n) / DEPOSIT_FEE_DIVISOR;
}

export function createTransactionReference(): string {
  return `TXN_${randomUUID().replaceAll('-', '').slice(0, 10)}`;
}

export async function createPendingDeposit(
  pool: Pool,
  input: { userId: string; idempotencyKey: string; amountXaf: bigint; feeXaf: bigint; phone: string; network: MobileOperator },
): Promise<{ transaction: DepositRow; created: boolean }> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const id = randomUUID();
    const reference = createTransactionReference();
    const inserted = await client.query<DepositRow>(
      `INSERT INTO transactions
         (id, reference, user_id, kind, status, step, amount_xaf, fee_xaf, counterparty_phone, network, idempotency_key)
       VALUES ($1, $2, $3, 'deposit', 'pending', 'collecting', $4::bigint, $5::bigint, $6, $7, $8)
       ON CONFLICT (user_id, idempotency_key) DO NOTHING
       RETURNING id, reference, user_id, kind, status, step, amount_xaf::text, fee_xaf::text,
                 network, rail_reference, error_code, ussd_hint, created_at`,
      [id, reference, input.userId, input.amountXaf.toString(), input.feeXaf.toString(), input.phone, input.network, input.idempotencyKey],
    );
    let transaction = inserted.rows[0];
    const created = Boolean(transaction);
    if (!transaction) {
      const existing = await client.query<DepositRow>(
        `SELECT id, reference, user_id, kind, status, step, amount_xaf::text, fee_xaf::text,
                network, rail_reference, error_code, ussd_hint, created_at
           FROM transactions
          WHERE user_id = $1 AND idempotency_key = $2`,
        [input.userId, input.idempotencyKey],
      );
      transaction = existing.rows[0];
    }
    if (!transaction) throw new Error('Could not read the idempotent transaction row.');
    await client.query('COMMIT');
    return { transaction, created };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

export async function saveCollectResult(
  pool: Pool,
  transactionId: string,
  result: { railReference: string; operator: MobileOperator; ussdHint?: string },
): Promise<void> {
  await pool.query(
    `UPDATE transactions
        SET rail_reference = COALESCE(rail_reference, $2),
            network = $3,
            ussd_hint = $4,
            step = CASE WHEN status = 'pending' THEN 'awaiting_approval' ELSE step END,
            updated_at = now()
      WHERE id = $1`,
    [transactionId, result.railReference, result.operator, result.ussdHint ?? null],
  );
}

export async function markDepositFailed(pool: Pool, transactionId: string, errorCode: string): Promise<void> {
  await pool.query(
    `UPDATE transactions
        SET status = 'failed', step = 'failed', error_code = $2, updated_at = now()
      WHERE id = $1 AND kind = 'deposit' AND status = 'pending'`,
    [transactionId, errorCode.slice(0, 64)],
  );
}

export async function expirePendingDeposit(pool: Pool, transactionId: string): Promise<void> {
  await pool.query(
    `UPDATE transactions
        SET status = 'failed', step = 'expired', error_code = 'DEPOSIT_EXPIRED', updated_at = now()
      WHERE id = $1 AND kind = 'deposit' AND status = 'pending'
        AND created_at <= now() - interval '10 minutes'`,
    [transactionId],
  );
}

export async function expireOverdueDeposits(pool: Pool): Promise<number> {
  const result = await pool.query(
    `UPDATE transactions
        SET status = 'failed', step = 'expired', error_code = 'DEPOSIT_EXPIRED', updated_at = now()
      WHERE kind = 'deposit' AND status = 'pending'
        AND created_at <= now() - interval '10 minutes'`,
  );
  return result.rowCount ?? 0;
}

/** Settles a successful collection at most once. Amount is the gross amount collected. */
export async function settleDeposit(
  pool: Pool,
  input: { transactionId: string; railReference: string; amountXaf: bigint; operator?: MobileOperator },
): Promise<'settled' | 'already_settled' | 'amount_mismatch' | 'not_pending'> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await client.query<DepositRow>(
      `SELECT id, reference, user_id, kind, status, step, amount_xaf::text, fee_xaf::text,
              network, rail_reference, error_code, ussd_hint, created_at
         FROM transactions WHERE id = $1 FOR UPDATE`,
      [input.transactionId],
    );
    const transaction = result.rows[0];
    if (!transaction || transaction.kind !== 'deposit') {
      await client.query('COMMIT');
      return 'not_pending';
    }
    if (transaction.status === 'success') {
      await client.query('COMMIT');
      return 'already_settled';
    }
    const lateExpiredDeposit = transaction.status === 'failed' && transaction.error_code === 'DEPOSIT_EXPIRED';
    if (transaction.status !== 'pending' && !lateExpiredDeposit) {
      await client.query('COMMIT');
      return 'not_pending';
    }
    const grossAmount = BigInt(transaction.amount_xaf);
    if (input.amountXaf !== grossAmount) {
      await client.query(
        `UPDATE transactions
            SET status = 'failed', step = 'failed', error_code = 'AMOUNT_MISMATCH', updated_at = now()
          WHERE id = $1`,
        [transaction.id],
      );
      await client.query('COMMIT');
      return 'amount_mismatch';
    }
    const operator = input.operator ?? transaction.network;
    if (operator !== 'mtn' && operator !== 'orange') {
      throw new Error('Deposit transaction has no valid mobile operator.');
    }

    const accounts = await client.query<{ id: string; kind: string }>(
      `SELECT id, kind FROM accounts
        WHERE (owner_user_id = $1 AND kind = 'wallet')
           OR (owner_user_id IS NULL AND kind = ANY($2::text[]))
        ORDER BY id FOR UPDATE`,
      [transaction.user_id, [`float_${operator}`, 'fee_revenue']],
    );
    const wallet = accounts.rows.find((account) => account.kind === 'wallet');
    const float = accounts.rows.find((account) => account.kind === `float_${operator}`);
    const fees = accounts.rows.find((account) => account.kind === 'fee_revenue');
    if (!wallet || !float || !fees) throw new Error('Deposit ledger accounts are missing.');

    const fee = BigInt(transaction.fee_xaf);
    if (fee >= grossAmount) throw new Error('Deposit fee must be less than the gross amount.');
    await postEntries(client, transaction.id, [
      { accountId: float.id, amountXaf: -grossAmount },
      { accountId: wallet.id, amountXaf: grossAmount - fee },
      { accountId: fees.id, amountXaf: fee },
    ]);
    await client.query(
      `UPDATE transactions
          SET status = 'success', step = 'completed', rail_reference = COALESCE(rail_reference, $2), network = $3,
              error_code = NULL, updated_at = now()
        WHERE id = $1`,
      [transaction.id, input.railReference, operator],
    );
    await client.query('COMMIT');
    return 'settled';
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}


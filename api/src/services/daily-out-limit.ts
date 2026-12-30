import type { PoolClient } from 'pg';

import { ApiError } from '../errors.js';

export const KYC_ZERO_DAILY_OUT_LIMIT_XAF = 500_000n;

export const outgoingTransactionKinds = [
  'withdrawal',
  'wallet_transfer',
  'momo_payout',
  'momo_to_momo',
  'pot_deposit',
  'pot_penalty',
] as const;

/** Call inside the money operation's transaction before recording its outgoing transaction. */
export async function assertDailyOutgoingLimit(
  client: PoolClient,
  userId: string,
  amountXaf: bigint,
): Promise<void> {
  if (amountXaf <= 0n) throw new Error('Outgoing amount must be a positive bigint.');

  const user = await client.query<{ kyc_level: number }>(
    'SELECT kyc_level FROM users WHERE id = $1 FOR UPDATE',
    [userId],
  );
  if (user.rowCount === 0) throw new ApiError(404, 'USER_NOT_FOUND', 'User not found.');
  if (user.rows[0]!.kyc_level > 0) return;

  const usage = await client.query<{ used_xaf: string }>(
    `SELECT COALESCE(SUM(amount_xaf), 0)::text AS used_xaf
       FROM transactions
      WHERE user_id = $1
        AND status = 'success'
        AND kind = ANY($2::text[])
        AND created_at >= (
          date_trunc('day', timezone('Africa/Douala', now()))
          AT TIME ZONE 'Africa/Douala'
        )
        AND created_at < (
          (date_trunc('day', timezone('Africa/Douala', now())) + interval '1 day')
          AT TIME ZONE 'Africa/Douala'
        )`,
    [userId, [...outgoingTransactionKinds]],
  );
  const usedXaf = BigInt(usage.rows[0]!.used_xaf);
  if (usedXaf + amountXaf > KYC_ZERO_DAILY_OUT_LIMIT_XAF) {
    throw new ApiError(409, 'DAILY_OUT_LIMIT_REACHED', 'The daily outgoing limit has been reached.', {
      daily_out_limit_xaf: KYC_ZERO_DAILY_OUT_LIMIT_XAF.toString(),
      daily_out_used_xaf: usedXaf.toString(),
    });
  }
}

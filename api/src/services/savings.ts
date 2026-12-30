import { randomUUID } from 'node:crypto';
import type { Logger } from 'pino';
import type { Pool, PoolClient } from 'pg';

import { ApiError } from '../errors.js';
import { LedgerError, postEntries } from '../ledger/post-entries.js';
import type { Rhythm } from './savings-types.js';

export interface PotRow {
  id: string;
  user_id: string;
  name: string;
  goal_xaf: string;
  rhythm: Rhythm;
  amount_xaf: string;
  penalty_pct: number;
  auto_save: boolean;
  next_due_at: Date;
  streak: number;
  best_streak: number;
  status: 'active' | 'completed' | 'closed';
  account_id: string;
  balance_xaf: string;
  created_at: Date;
}

export interface PotEventRow {
  id: string;
  pot_id: string;
  type: 'deposit' | 'auto_save' | 'missed' | 'penalty' | 'collect' | 'quit';
  amount_xaf: string;
  transaction_id: string | null;
  created_at: Date;
  reference: string | null;
}

export interface PotTransaction {
  id: string;
  reference: string;
  kind: string;
  status: 'success' | 'failed';
  step: string;
  amount_xaf: string;
  fee_xaf: string;
}

interface LockedPotRow extends PotRow {}

const potSelect = `p.id, p.user_id, p.name, p.goal_xaf::text, p.rhythm,
  p.amount_xaf::text, p.penalty_pct, p.auto_save, p.next_due_at, p.streak,
  p.best_streak, p.status, p.account_id, a.balance_xaf::text, p.created_at`;

const periodInterval: Record<Rhythm, string> = {
  daily: '1 day',
  weekly: '1 week',
  monthly: '1 month',
};

function transactionReference(): string {
  return `TXN_${randomUUID().replaceAll('-', '').slice(0, 10)}`;
}

export function calculateQuitCost(balanceXaf: bigint, goalXaf: bigint): bigint {
  if (balanceXaf <= 0n || goalXaf <= 0n) return 0n;
  const ninetyNinePercent = goalXaf * 99n;
  if (balanceXaf * 100n >= ninetyNinePercent) return ceilDiv(balanceXaf * 2n, 100n);
  const numerator = balanceXaf * (990n * goalXaf - 800n * balanceXaf);
  const denominator = 9_900n * goalXaf;
  return ceilDiv(numerator, denominator);
}

function ceilDiv(numerator: bigint, denominator: bigint): bigint {
  return numerator === 0n ? 0n : (numerator + denominator - 1n) / denominator;
}

export async function createPot(
  pool: Pool,
  input: { userId: string; name: string; goalXaf: bigint; rhythm: Rhythm; amountXaf: bigint; penaltyPct: number; autoSave: boolean },
): Promise<PotRow> {
  const client = await pool.connect();
  const potId = randomUUID();
  const accountId = randomUUID();
  try {
    await client.query('BEGIN');
    await client.query(
      `INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
       VALUES ($1, $2, 'savings_pot', 0)`,
      [accountId, input.userId],
    );
    await client.query(
      `INSERT INTO savings_pots
         (id, user_id, name, goal_xaf, rhythm, amount_xaf, penalty_pct, auto_save, next_due_at, account_id)
       VALUES ($1, $2, $3, $4::bigint, $5, $6::bigint, $7, $8,
               now() + CASE $5 WHEN 'daily' THEN interval '1 day'
                               WHEN 'weekly' THEN interval '1 week'
                               ELSE interval '1 month' END,
               $9)`,
      [potId, input.userId, input.name, input.goalXaf.toString(), input.rhythm, input.amountXaf.toString(), input.penaltyPct, input.autoSave, accountId],
    );
    await client.query('COMMIT');
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
  const pot = await getPot(pool, input.userId, potId);
  if (!pot) throw new Error('Created savings pot could not be read.');
  return pot;
}

export async function listPots(pool: Pool, userId: string): Promise<PotRow[]> {
  const result = await pool.query<PotRow>(
    `SELECT ${potSelect} FROM savings_pots p JOIN accounts a ON a.id = p.account_id
      WHERE p.user_id = $1 ORDER BY p.server_seq DESC`,
    [userId],
  );
  return result.rows;
}

export async function getPot(pool: Pool, userId: string, potId: string): Promise<PotRow | null> {
  const result = await pool.query<PotRow>(
    `SELECT ${potSelect} FROM savings_pots p JOIN accounts a ON a.id = p.account_id
      WHERE p.user_id = $1 AND p.id = $2`,
    [userId, potId],
  );
  return result.rows[0] ?? null;
}

export async function getPotEvents(pool: Pool, userId: string, potId: string): Promise<PotEventRow[]> {
  const result = await pool.query<PotEventRow>(
    `SELECT e.id, e.pot_id, e.type, e.amount_xaf::text, e.transaction_id, e.created_at, t.reference
       FROM pot_events e JOIN savings_pots p ON p.id = e.pot_id
       LEFT JOIN transactions t ON t.id = e.transaction_id
      WHERE p.user_id = $1 AND p.id = $2 ORDER BY e.server_seq DESC`,
    [userId, potId],
  );
  return result.rows;
}

export async function updatePotAutoSave(pool: Pool, userId: string, potId: string, autoSave: boolean): Promise<PotRow> {
  const result = await pool.query(
    `UPDATE savings_pots SET auto_save = $3
      WHERE id = $1 AND user_id = $2 AND status = 'active'`,
    [potId, userId, autoSave],
  );
  if (!result.rowCount) throw new ApiError(404, 'POT_NOT_FOUND', 'Active savings pot was not found.');
  const pot = await getPot(pool, userId, potId);
  if (!pot) throw new ApiError(404, 'POT_NOT_FOUND', 'Savings pot was not found.');
  return pot;
}

export async function depositIntoPot(
  pool: Pool,
  input: { userId: string; potId: string; idempotencyKey: string; amountXaf: bigint },
): Promise<{ transaction: PotTransaction; pot: PotRow }> {
  return moveToPot(pool, input, 'deposit');
}

async function moveToPot(
  pool: Pool,
  input: { userId: string; potId: string; idempotencyKey: string; amountXaf: bigint },
  eventType: 'deposit' | 'auto_save',
): Promise<{ transaction: PotTransaction; pot: PotRow }> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const pot = await lockPot(client, input.userId, input.potId);
    await lockUser(client, input.userId);
    const existing = await findIdempotentTransaction(client, input.userId, input.idempotencyKey, 'pot_deposit', input.potId);
    if (existing) {
      await client.query('COMMIT');
      const current = await getPot(pool, input.userId, input.potId);
      if (!current) throw new Error('Savings pot disappeared after idempotent read.');
      return { transaction: existing, pot: current };
    }
    if (pot.status !== 'active') throw new ApiError(409, 'POT_NOT_ACTIVE', 'This savings pot is not active.');
    const currentBalance = BigInt(pot.balance_xaf);
    const remaining = BigInt(pot.goal_xaf) > currentBalance ? BigInt(pot.goal_xaf) - currentBalance : 0n;
    const amount = input.amountXaf < remaining ? input.amountXaf : remaining;
    if (amount <= 0n) throw new ApiError(409, 'POT_GOAL_REACHED', 'This savings pot has reached its goal.');
    if (eventType === 'deposit') await assertDailyPotDepositLimit(client, input.userId, amount);

    const wallet = await walletAccount(client, input.userId);
    const transaction = await insertTransaction(client, {
      userId: input.userId,
      kind: 'pot_deposit',
      amountXaf: amount,
      feeXaf: 0n,
      counterparty: `Savings pot: ${pot.name}`,
      idempotencyKey: eventType === 'deposit' ? input.idempotencyKey : null,
      relatedPotId: pot.id,
    });
    await postEntries(client, transaction.id, [
      { accountId: wallet.id, amountXaf: -amount },
      { accountId: pot.account_id, amountXaf: amount },
    ]);
    await insertPotEvent(client, pot.id, eventType, amount, transaction.id);
    if (currentBalance + amount >= BigInt(pot.goal_xaf)) {
      await client.query(`UPDATE savings_pots SET status = 'completed' WHERE id = $1`, [pot.id]);
    }
    await client.query('COMMIT');
    const current = await getPot(pool, input.userId, input.potId);
    if (!current) throw new Error('Savings pot disappeared after deposit.');
    return { transaction, pot: current };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw mapLedgerError(error);
  } finally {
    client.release();
  }
}

export async function collectPot(
  pool: Pool,
  input: { userId: string; potId: string; idempotencyKey: string },
): Promise<{ transaction: PotTransaction; pot: PotRow }> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const pot = await lockPot(client, input.userId, input.potId);
    await lockUser(client, input.userId);
    const existing = await findIdempotentTransaction(client, input.userId, input.idempotencyKey, 'pot_collect', input.potId);
    if (existing) {
      await client.query('COMMIT');
      const current = await getPot(pool, input.userId, input.potId);
      if (!current) throw new Error('Savings pot disappeared after idempotent read.');
      return { transaction: existing, pot: current };
    }
    const balance = BigInt(pot.balance_xaf);
    if (balance < BigInt(pot.goal_xaf)) {
      throw new ApiError(409, 'POT_GOAL_NOT_REACHED', 'The savings pot can be collected after it reaches its goal.');
    }
    if (pot.status === 'closed') throw new ApiError(409, 'POT_CLOSED', 'This savings pot is closed.');
    if (balance <= 0n) throw new ApiError(409, 'POT_EMPTY', 'This savings pot has no balance to collect.');
    const wallet = await walletAccount(client, input.userId);
    const transaction = await insertTransaction(client, {
      userId: input.userId,
      kind: 'pot_collect',
      amountXaf: balance,
      feeXaf: 0n,
      counterparty: `Savings pot: ${pot.name}`,
      idempotencyKey: input.idempotencyKey,
      relatedPotId: pot.id,
    });
    await postEntries(client, transaction.id, [
      { accountId: pot.account_id, amountXaf: -balance },
      { accountId: wallet.id, amountXaf: balance },
    ]);
    await insertPotEvent(client, pot.id, 'collect', balance, transaction.id);
    await client.query(`UPDATE savings_pots SET status = 'completed' WHERE id = $1`, [pot.id]);
    await client.query('COMMIT');
    const current = await getPot(pool, input.userId, input.potId);
    if (!current) throw new Error('Savings pot disappeared after collect.');
    return { transaction, pot: current };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw mapLedgerError(error);
  } finally {
    client.release();
  }
}

export async function quitCostPreview(pool: Pool, userId: string, potId: string): Promise<{ balanceXaf: string; costXaf: string; payoutXaf: string }> {
  const pot = await getPot(pool, userId, potId);
  if (!pot) throw new ApiError(404, 'POT_NOT_FOUND', 'Savings pot was not found.');
  if (pot.status !== 'active') throw new ApiError(409, 'POT_NOT_ACTIVE', 'Only an active savings pot has an early-quit cost.');
  const balance = BigInt(pot.balance_xaf);
  const cost = calculateQuitCost(balance, BigInt(pot.goal_xaf));
  return { balanceXaf: balance.toString(), costXaf: cost.toString(), payoutXaf: (balance - cost).toString() };
}

export async function quitPot(
  pool: Pool,
  input: { userId: string; potId: string; idempotencyKey: string },
): Promise<{ transaction: PotTransaction; pot: PotRow }> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const pot = await lockPot(client, input.userId, input.potId);
    await lockUser(client, input.userId);
    const existing = await findIdempotentTransaction(client, input.userId, input.idempotencyKey, 'pot_quit', input.potId);
    if (existing) {
      await client.query('COMMIT');
      const current = await getPot(pool, input.userId, input.potId);
      if (!current) throw new Error('Savings pot disappeared after idempotent read.');
      return { transaction: existing, pot: current };
    }
    if (pot.status !== 'active') throw new ApiError(409, 'POT_NOT_ACTIVE', 'Only an active savings pot can be quit early.');
    const balance = BigInt(pot.balance_xaf);
    if (balance <= 0n) throw new ApiError(409, 'POT_EMPTY', 'This savings pot has no balance to withdraw.');
    const cost = calculateQuitCost(balance, BigInt(pot.goal_xaf));
    const payout = balance - cost;
    const wallet = await walletAccount(client, input.userId);
    const penalty = await systemAccount(client, 'penalty_revenue');
    const transaction = await insertTransaction(client, {
      userId: input.userId,
      kind: 'pot_quit',
      amountXaf: balance,
      feeXaf: cost,
      counterparty: `Savings pot quit: ${pot.name}`,
      idempotencyKey: input.idempotencyKey,
      relatedPotId: pot.id,
    });
    await postEntries(client, transaction.id, [
      { accountId: pot.account_id, amountXaf: -balance },
      { accountId: wallet.id, amountXaf: payout },
      { accountId: penalty.id, amountXaf: cost },
    ]);
    await insertPotEvent(client, pot.id, 'quit', payout, transaction.id);
    if (cost > 0n) await insertPotEvent(client, pot.id, 'penalty', cost, transaction.id);
    await client.query(`UPDATE savings_pots SET status = 'closed' WHERE id = $1`, [pot.id]);
    await client.query('COMMIT');
    const current = await getPot(pool, input.userId, input.potId);
    if (!current) throw new Error('Savings pot disappeared after quit.');
    return { transaction, pot: current };
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw mapLedgerError(error);
  } finally {
    client.release();
  }
}

export async function runSavingsScheduler(pool: Pool, logger: Logger, now = new Date()): Promise<number> {
  const client = await pool.connect();
  let duePots = 0;
  try {
    await client.query('BEGIN');
    const due = await client.query<LockedPotRow>(
      `SELECT ${potSelect}
         FROM savings_pots p JOIN accounts a ON a.id = p.account_id
        WHERE p.status = 'active' AND p.next_due_at <= $1
        ORDER BY p.next_due_at, p.id
        LIMIT 100
        FOR UPDATE OF p SKIP LOCKED`,
      [now],
    );
    for (const pot of due.rows) {
      duePots += 1;
      await lockUser(client, pot.user_id);
      let nextDueAt = new Date(pot.next_due_at);
      const currentPotBalance = await client.query<{ balance_xaf: string }>(
        'SELECT balance_xaf::text FROM accounts WHERE id = $1',
        [pot.account_id],
      );
      let balance = BigInt(currentPotBalance.rows[0]!.balance_xaf);
      let streak = pot.streak;
      let bestStreak = pot.best_streak;
      let active = true;
      if (balance >= BigInt(pot.goal_xaf)) {
        await client.query(`UPDATE savings_pots SET status = 'completed' WHERE id = $1`, [pot.id]);
        continue;
      }
      for (let catchup = 0; catchup < 3 && active && nextDueAt <= now; catchup += 1) {
        const interval = periodInterval[pot.rhythm];
        const manual = await client.query<{ deposited: boolean }>(
          `SELECT EXISTS (
             SELECT 1 FROM pot_events
              WHERE pot_id = $1 AND type = 'deposit'
                AND created_at >= ($2::timestamptz - $3::interval)
                AND created_at < $2::timestamptz
           ) AS deposited`,
          [pot.id, nextDueAt, interval],
        );
        const wallet = await walletAccount(client, pot.user_id);
        const penaltyRevenue = await systemAccount(client, 'penalty_revenue');
        const lockedAccounts = await client.query<{ id: string; kind: string; balance_xaf: string }>(
          `SELECT id, kind, balance_xaf::text FROM accounts
            WHERE id = ANY($1::uuid[]) ORDER BY id FOR UPDATE`,
          [[wallet.id, pot.account_id, penaltyRevenue.id]],
        );
        const walletRow = lockedAccounts.rows.find((account) => account.id === wallet.id);
        if (!walletRow) throw new Error('Wallet account is missing during savings cycle.');
        const walletBalance = BigInt(walletRow.balance_xaf);
        const remaining = BigInt(pot.goal_xaf) > balance ? BigInt(pot.goal_xaf) - balance : 0n;
        const scheduledAmount = BigInt(pot.amount_xaf) < remaining ? BigInt(pot.amount_xaf) : remaining;
        let successfulCycle = false;
        let dailyLimitAllowsSave = true;

        if (pot.auto_save && scheduledAmount > 0n) {
          try {
            await assertDailyPotDepositLimit(client, pot.user_id, scheduledAmount);
          } catch (error) {
            if (error instanceof ApiError && error.code === 'DAILY_OUT_LIMIT_REACHED') dailyLimitAllowsSave = false;
            else throw error;
          }
        }

        if (!pot.auto_save && manual.rows[0]?.deposited) {
          successfulCycle = true;
        } else if (pot.auto_save && dailyLimitAllowsSave && scheduledAmount > 0n && walletBalance >= scheduledAmount) {
          const transaction = await insertTransaction(client, {
            userId: pot.user_id,
            kind: 'pot_deposit',
            amountXaf: scheduledAmount,
            feeXaf: 0n,
            counterparty: `Savings pot: ${pot.name}`,
            idempotencyKey: null,
            relatedPotId: pot.id,
          });
          await postEntries(client, transaction.id, [
            { accountId: wallet.id, amountXaf: -scheduledAmount },
            { accountId: pot.account_id, amountXaf: scheduledAmount },
          ]);
          await insertPotEvent(client, pot.id, 'auto_save', scheduledAmount, transaction.id);
          balance += scheduledAmount;
          successfulCycle = true;
          if (balance >= BigInt(pot.goal_xaf)) active = false;
        }

        if (successfulCycle) {
          streak += 1;
          bestStreak = Math.max(bestStreak, streak);
          await client.query(
            `UPDATE savings_pots SET streak = $2, best_streak = $3,
                    status = CASE WHEN $4 THEN 'completed' ELSE status END
              WHERE id = $1`,
            [pot.id, streak, bestStreak, !active],
          );
        } else {
          streak = 0;
          await client.query(`UPDATE savings_pots SET streak = 0 WHERE id = $1`, [pot.id]);
          await insertPotEvent(client, pot.id, 'missed', BigInt(pot.amount_xaf), null);
          const expectedPenalty = ceilDiv(BigInt(pot.amount_xaf) * BigInt(pot.penalty_pct), 100n);
          const affordablePenalty = expectedPenalty < walletBalance ? expectedPenalty : walletBalance;
          const dailyRemaining = await dailyOutgoingRemaining(client, pot.user_id);
          const penaltyAmount = dailyRemaining === null || dailyRemaining >= affordablePenalty
            ? affordablePenalty
            : dailyRemaining;
          let penaltyTransaction: PotTransaction | null = null;
          if (penaltyAmount > 0n) {
            penaltyTransaction = await insertTransaction(client, {
              userId: pot.user_id,
              kind: 'pot_penalty',
              amountXaf: penaltyAmount,
              feeXaf: 0n,
              counterparty: 'Savings penalty',
              idempotencyKey: null,
              relatedPotId: pot.id,
            });
            await postEntries(client, penaltyTransaction.id, [
              { accountId: wallet.id, amountXaf: -penaltyAmount },
              { accountId: penaltyRevenue.id, amountXaf: penaltyAmount },
            ]);
          }
          await insertPotEvent(client, pot.id, 'penalty', penaltyAmount, penaltyTransaction?.id ?? null);
        }

        const advanced = await client.query<{ next_due_at: Date }>(
          `UPDATE savings_pots SET next_due_at = next_due_at + $2::interval
            WHERE id = $1 RETURNING next_due_at`,
          [pot.id, interval],
        );
        nextDueAt = advanced.rows[0]!.next_due_at;
      }
    }
    await client.query('COMMIT');
    return duePots;
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    logger.error({ errorName: error instanceof Error ? error.name : 'UnknownError' }, 'savings scheduler failed');
    throw mapLedgerError(error);
  } finally {
    client.release();
  }
}

async function lockPot(client: PoolClient, userId: string, potId: string): Promise<LockedPotRow> {
  const result = await client.query<LockedPotRow>(
    `SELECT ${potSelect} FROM savings_pots p JOIN accounts a ON a.id = p.account_id
      WHERE p.user_id = $1 AND p.id = $2 FOR UPDATE OF p`,
    [userId, potId],
  );
  const pot = result.rows[0];
  if (!pot) throw new ApiError(404, 'POT_NOT_FOUND', 'Savings pot was not found.');
  return pot;
}

async function lockUser(client: PoolClient, userId: string): Promise<void> {
  const result = await client.query('SELECT id FROM users WHERE id = $1 FOR UPDATE', [userId]);
  if (!result.rows[0]) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
}

async function walletAccount(client: PoolClient, userId: string): Promise<{ id: string }> {
  const result = await client.query<{ id: string }>(
    `SELECT id FROM accounts WHERE owner_user_id = $1 AND kind = 'wallet'`,
    [userId],
  );
  const account = result.rows[0];
  if (!account) throw new Error('Wallet account is missing.');
  return account;
}

async function systemAccount(client: PoolClient, kind: 'penalty_revenue'): Promise<{ id: string }> {
  const result = await client.query<{ id: string }>(
    `SELECT id FROM accounts WHERE owner_user_id IS NULL AND kind = $1`,
    [kind],
  );
  const account = result.rows[0];
  if (!account) throw new Error(`System account ${kind} is missing.`);
  return account;
}

async function insertTransaction(
  client: PoolClient,
  input: {
    userId: string;
    kind: 'pot_deposit' | 'pot_collect' | 'pot_quit' | 'pot_penalty';
    amountXaf: bigint;
    feeXaf: bigint;
    counterparty: string;
    idempotencyKey: string | null;
    relatedPotId: string;
  },
): Promise<PotTransaction> {
  const id = randomUUID();
  const result = await client.query<PotTransaction>(
    `INSERT INTO transactions
       (id, reference, user_id, kind, status, step, amount_xaf, fee_xaf, counterparty,
        network, idempotency_key, savings_pot_id)
     VALUES ($1, $2, $3, $4, 'success', 'completed', $5::bigint, $6::bigint, $7, 'wallet', $8, $9)
     RETURNING id, reference, kind, status, step, amount_xaf::text, fee_xaf::text`,
    [id, transactionReference(), input.userId, input.kind, input.amountXaf.toString(), input.feeXaf.toString(), input.counterparty, input.idempotencyKey, input.relatedPotId],
  );
  const transaction = result.rows[0];
  if (!transaction) throw new Error('Could not create savings transaction.');
  return transaction;
}

async function insertPotEvent(
  client: PoolClient,
  potId: string,
  type: PotEventRow['type'],
  amountXaf: bigint,
  transactionId: string | null,
): Promise<void> {
  await client.query(
    `INSERT INTO pot_events (id, pot_id, type, amount_xaf, transaction_id)
     VALUES ($1, $2, $3, $4::bigint, $5)`,
    [randomUUID(), potId, type, amountXaf.toString(), transactionId],
  );
}

async function findIdempotentTransaction(
  client: PoolClient,
  userId: string,
  idempotencyKey: string,
  expectedKind: string,
  potId: string,
): Promise<PotTransaction | null> {
  const result = await client.query<PotTransaction & { savings_pot_id: string | null }>(
    `SELECT id, reference, kind, status, step, amount_xaf::text, fee_xaf::text, savings_pot_id
       FROM transactions WHERE user_id = $1 AND idempotency_key = $2 FOR UPDATE`,
    [userId, idempotencyKey],
  );
  const transaction = result.rows[0];
  if (!transaction) return null;
  if (transaction.kind !== expectedKind || transaction.savings_pot_id !== potId) {
    throw new ApiError(409, 'IDEMPOTENCY_KEY_CONFLICT', 'Idempotency-Key was already used for another operation.');
  }
  return transaction;
}

async function assertDailyPotDepositLimit(client: PoolClient, userId: string, amountXaf: bigint): Promise<void> {
  const user = await client.query<{ kyc_level: number }>('SELECT kyc_level FROM users WHERE id = $1 FOR UPDATE', [userId]);
  if (!user.rows[0]) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
  if (user.rows[0].kyc_level > 0) return;
  const remaining = await dailyOutgoingRemaining(client, userId);
  if (remaining !== null && amountXaf > remaining) {
    const used = 500_000n - remaining;
    throw new ApiError(409, 'DAILY_OUT_LIMIT_REACHED', 'The daily outgoing limit has been reached.', {
      daily_out_limit_xaf: '500000',
      daily_out_used_xaf: used.toString(),
    });
  }
}

async function dailyOutgoingRemaining(client: PoolClient, userId: string): Promise<bigint | null> {
  const user = await client.query<{ kyc_level: number }>('SELECT kyc_level FROM users WHERE id = $1', [userId]);
  if (!user.rows[0]) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
  if (user.rows[0].kyc_level > 0) return null;
  const usage = await client.query<{ used_xaf: string }>(
    `SELECT COALESCE(SUM(amount_xaf), 0)::text AS used_xaf FROM transactions
      WHERE user_id = $1 AND kind IN ('withdrawal', 'wallet_transfer', 'momo_payout', 'momo_to_momo', 'pot_deposit', 'pot_penalty')
        AND status = 'success'
        AND created_at >= (date_trunc('day', timezone('Africa/Douala', now())) AT TIME ZONE 'Africa/Douala')
        AND created_at < ((date_trunc('day', timezone('Africa/Douala', now())) + interval '1 day') AT TIME ZONE 'Africa/Douala')`,
    [userId],
  );
  const remaining = 500_000n - BigInt(usage.rows[0]!.used_xaf);
  return remaining > 0n ? remaining : 0n;
}

function mapLedgerError(error: unknown): unknown {
  if (error instanceof LedgerError && error.code === 'INSUFFICIENT_FUNDS') {
    return new ApiError(409, 'INSUFFICIENT_FUNDS', 'Your wallet balance is too low.');
  }
  return error;
}

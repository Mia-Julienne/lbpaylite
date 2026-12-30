import { randomUUID } from 'node:crypto';
import type { Pool, PoolClient } from 'pg';

import { assertDailyOutgoingLimit } from './daily-out-limit.js';
import { ApiError } from '../errors.js';
import { LedgerError, postEntries } from '../ledger/post-entries.js';
import { RailPendingError, RailRejectedError, type MobileOperator, type MoneyRail, type WebhookResult } from '../rails/MoneyRail.js';

const XAF_LIMIT = 500_000n;
const BPS = 10_000n;

export interface TransferInput {
  userId: string;
  idempotencyKey: string;
  to: string;
  recipientHandle?: string;
  recipientPhone?: string;
  recipientNetwork?: MobileOperator;
  amountXaf: bigint;
  payWith: 'wallet' | MobileOperator;
  payerPhone?: string;
  transactionKind?: 'withdrawal';
}

export interface TransferRow {
  id: string;
  reference: string;
  user_id: string;
  kind: string;
  status: 'pending' | 'success' | 'failed';
  step: string | null;
  amount_xaf: string;
  fee_xaf: string;
  network: string | null;
  collect_network: MobileOperator | null;
  counterparty: string | null;
  counterparty_phone: string | null;
  payer_phone: string | null;
  rail_reference: string | null;
  collect_rail_reference: string | null;
  payout_rail_reference: string | null;
  error_code: string | null;
  ussd_hint: string | null;
  related_transaction_id: string | null;
  created_at: Date;
}

export type TransferAdvanceResult = 'settled' | 'failed' | 'pending' | 'already_done';

function reference(): string {
  return `TXN_${randomUUID().replaceAll('-', '').slice(0, 10)}`;
}

export function calculateTransferFee(amountXaf: bigint, rateBps: bigint): bigint {
  if (amountXaf < 1_000n || amountXaf > XAF_LIMIT) {
    throw new RangeError('Transfer amount must be between 1,000 and 500,000 XAF.');
  }
  return (amountXaf * rateBps + BPS - 1n) / BPS;
}

const selectTransfer = `id, reference, user_id, kind, status, step, amount_xaf::text, fee_xaf::text,
  network, collect_network, counterparty, counterparty_phone, rail_reference,
  collect_rail_reference, payout_rail_reference, payer_phone, error_code, related_transaction_id, ussd_hint, created_at`;

export async function prepareTransfer(pool: Pool, input: TransferInput): Promise<{ transaction: TransferRow; created: boolean }> {
  if (input.amountXaf < 1_000n || input.amountXaf > XAF_LIMIT) {
    throw new ApiError(400, 'AMOUNT_INVALID', 'Transfer amount must be between 1,000 and 500,000 XAF.');
  }
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const caller = await client.query<{ id: string }>('SELECT id FROM users WHERE id = $1 FOR UPDATE', [input.userId]);
    if (!caller.rows[0]) throw new ApiError(401, 'AUTH_INVALID', 'Authentication token is invalid or expired.');
    const existing = await client.query<TransferRow>(
      `SELECT ${selectTransfer} FROM transactions WHERE user_id = $1 AND idempotency_key = $2 FOR UPDATE`,
      [input.userId, input.idempotencyKey],
    );
    if (existing.rows[0]) {
      await client.query('COMMIT');
      return { transaction: existing.rows[0], created: false };
    }
    await assertDailyOutgoingLimit(client, input.userId, input.amountXaf);

    const internalReceiver = input.payWith === 'wallet' ? await findWalletReceiver(client, input) : null;
    if (internalReceiver?.id === input.userId) {
      throw new ApiError(400, 'SELF_TRANSFER', 'You cannot send money to yourself.');
    }

    if (internalReceiver) {
      const created = await insertTransaction(client, input, {
        kind: 'wallet_transfer',
        status: 'success',
        step: 'completed',
        feeXaf: 0n,
        network: 'wallet',
        counterparty: internalReceiver.handle,
        counterpartyPhone: internalReceiver.phone,
      });
      if (!created.created) {
        await client.query('COMMIT');
        return { transaction: created.transaction, created: false };
      }
      const wallets = await client.query<{ id: string; owner_user_id: string }>(
        `SELECT id, owner_user_id FROM accounts
          WHERE owner_user_id = ANY($1::uuid[]) AND kind = 'wallet'
          ORDER BY id FOR UPDATE`,
        [ [input.userId, internalReceiver.id] ],
      );
      const sender = wallets.rows.find((account) => account.owner_user_id === input.userId);
      const receiver = wallets.rows.find((account) => account.owner_user_id === internalReceiver.id);
      if (!sender || !receiver) throw new Error('A transfer wallet account is missing.');
      await postEntries(client, created.transaction.id, [
        { accountId: sender.id, amountXaf: -input.amountXaf },
        { accountId: receiver.id, amountXaf: input.amountXaf },
      ]);
      await client.query('COMMIT');
      return created;
    }

    if (input.payWith === 'wallet') {
      const network = input.recipientNetwork;
      if (!input.recipientPhone || !network) {
        throw new ApiError(400, 'RECIPIENT_INVALID', 'A supported mobile number is required.');
      }
      const fee = calculateTransferFee(input.amountXaf, 250n);
      const created = await insertTransaction(client, input, {
        kind: input.transactionKind ?? 'momo_payout',
        status: 'pending',
        step: 'paying_out',
        feeXaf: fee,
        network,
        counterparty: input.recipientPhone,
        counterpartyPhone: input.recipientPhone,
      });
      if (!created.created) {
        await client.query('COMMIT');
        return { transaction: created.transaction, created: false };
      }
      const suspense = await getSystemAccount(client, 'suspense');
      const wallet = await getWallet(client, input.userId);
      const gross = input.amountXaf + fee;
      await postEntries(client, created.transaction.id, [
        { accountId: wallet.id, amountXaf: -gross },
        { accountId: suspense.id, amountXaf: gross },
      ]);
      await client.query('COMMIT');
      return created;
    }

    const receiverNetwork = input.recipientNetwork;
    if (!input.recipientPhone || !receiverNetwork || !input.payerPhone) {
      throw new ApiError(400, 'RECIPIENT_INVALID', 'Supported payer and recipient mobile numbers are required.');
    }
    const fee = calculateTransferFee(input.amountXaf, 350n);
    const float = await client.query<{ id: string; balance_xaf: string }>(
      `SELECT id, balance_xaf::text FROM accounts
        WHERE owner_user_id IS NULL AND kind = $1 FOR UPDATE`,
      [`float_${receiverNetwork}`],
    );
    const availableFloat = float.rows[0] ? -BigInt(float.rows[0].balance_xaf) : 0n;
    const hasFloat = availableFloat >= input.amountXaf;
    const created = await insertTransaction(client, input, {
      kind: 'momo_to_momo',
      status: hasFloat ? 'pending' : 'failed',
      step: hasFloat ? 'collecting' : 'failed',
      feeXaf: fee,
      network: receiverNetwork,
      counterparty: input.recipientPhone,
      counterpartyPhone: input.recipientPhone,
      payerPhone: input.payerPhone,
      collectNetwork: input.payWith,
      errorCode: hasFloat ? null : 'RAIL_UNAVAILABLE',
    });
    if (!hasFloat && created.created) {
      await client.query('COMMIT');
      return created;
    }
    await client.query('COMMIT');
    return created;
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

async function findWalletReceiver(
  client: PoolClient,
  input: TransferInput,
): Promise<{ id: string; handle: string; phone: string } | null> {
  if (input.recipientHandle) {
    const result = await client.query<{ id: string; handle: string; phone: string }>(
      'SELECT id, handle, phone FROM users WHERE handle = $1',
      [input.recipientHandle.replace(/^@/, '').toLowerCase()],
    );
    const receiver = result.rows[0];
    if (!receiver) throw new ApiError(404, 'RECIPIENT_NOT_FOUND', 'LBPay recipient was not found.');
    return receiver;
  }
  if (!input.recipientPhone) throw new ApiError(400, 'RECIPIENT_INVALID', 'A handle or phone number is required.');
  const result = await client.query<{ id: string; handle: string; phone: string }>(
    'SELECT id, handle, phone FROM users WHERE phone = $1',
    [input.recipientPhone],
  );
  return result.rows[0] ?? null;
}

async function insertTransaction(
  client: PoolClient,
  input: TransferInput,
  options: {
    kind: string;
    status: 'pending' | 'success' | 'failed';
    step: string;
    feeXaf: bigint;
    network: string;
    counterparty: string;
    counterpartyPhone: string;
    payerPhone?: string;
    collectNetwork?: MobileOperator;
    errorCode?: string | null;
  },
): Promise<{ transaction: TransferRow; created: boolean }> {
  const id = randomUUID();
  const txReference = reference();
  const result = await client.query<TransferRow>(
    `INSERT INTO transactions
       (id, reference, user_id, kind, status, step, amount_xaf, fee_xaf, network,
        counterparty, counterparty_phone, payer_phone, collect_network, idempotency_key, error_code)
     VALUES ($1, $2, $3, $4, $5, $6, $7::bigint, $8::bigint, $9, $10, $11, $12, $13, $14, $15)
     ON CONFLICT (user_id, idempotency_key) DO NOTHING
     RETURNING ${selectTransfer}`,
    [id, txReference, input.userId, options.kind, options.status, options.step, input.amountXaf.toString(),
      options.feeXaf.toString(), options.network, options.counterparty, options.counterpartyPhone,
      options.payerPhone ?? null, options.collectNetwork ?? null, input.idempotencyKey, options.errorCode ?? null],
  );
  if (result.rows[0]) return { transaction: result.rows[0], created: true };
  const existing = await client.query<TransferRow>(
    `SELECT ${selectTransfer} FROM transactions WHERE user_id = $1 AND idempotency_key = $2`,
    [input.userId, input.idempotencyKey],
  );
  const transaction = existing.rows[0];
  if (!transaction) throw new Error('Could not read the idempotent transfer row.');
  return { transaction, created: false };
}

async function getSystemAccount(client: PoolClient, kind: string): Promise<{ id: string; balance_xaf?: string }> {
  const result = await client.query<{ id: string; balance_xaf: string }>(
    `SELECT id, balance_xaf::text FROM accounts WHERE owner_user_id IS NULL AND kind = $1`,
    [kind],
  );
  const account = result.rows[0];
  if (!account) throw new Error(`System ledger account ${kind} is missing.`);
  return account;
}

async function getWallet(client: PoolClient, userId: string): Promise<{ id: string }> {
  const result = await client.query<{ id: string }>(
    `SELECT id FROM accounts WHERE owner_user_id = $1 AND kind = 'wallet'`,
    [userId],
  );
  const wallet = result.rows[0];
  if (!wallet) throw new Error('Wallet account is missing.');
  return wallet;
}

export async function saveTransferRailReference(
  pool: Pool,
  transactionId: string,
  phase: 'collect' | 'payout',
  railReference: string,
  operator?: MobileOperator,
  ussdHint?: string,
): Promise<void> {
  const column = phase === 'collect' ? 'collect_rail_reference' : 'payout_rail_reference';
  await pool.query(
    `UPDATE transactions
        SET ${column} = COALESCE(${column}, $2), rail_reference = $2,
            collect_network = CASE WHEN $3::text IS NULL THEN collect_network ELSE $3 END,
            ussd_hint = COALESCE(ussd_hint, $4),
            error_code = NULL, updated_at = now()
      WHERE id = $1 AND status = 'pending'`,
    [transactionId, railReference, operator ?? null, ussdHint ?? null],
  );
}

export async function markTransferUncertain(pool: Pool, transactionId: string): Promise<void> {
  await pool.query(
    `UPDATE transactions SET error_code = 'RAIL_PENDING', updated_at = now()
      WHERE id = $1 AND status = 'pending'`,
    [transactionId],
  );
}

export async function failTransfer(pool: Pool, transactionId: string, code: string): Promise<void> {
  await pool.query(
    `UPDATE transactions SET status = 'failed', step = 'failed', error_code = $2, updated_at = now()
      WHERE id = $1 AND status = 'pending'`,
    [transactionId, code.slice(0, 64)],
  );
}

export async function failMomoCollection(pool: Pool, transactionId: string, code: string): Promise<void> {
  await pool.query(
    `UPDATE transactions SET status = 'failed', step = 'failed', error_code = $2, updated_at = now()
      WHERE id = $1 AND kind = 'momo_to_momo' AND status = 'pending' AND step = 'collecting'`,
    [transactionId, code.slice(0, 64)],
  );
}

export async function recordMomoCollection(
  pool: Pool,
  input: { transactionId: string; railReference: string; amountXaf: bigint; operator: MobileOperator },
): Promise<'transitioned' | 'already_transitioned' | 'not_pending' | 'amount_mismatch'> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await client.query<TransferRow>(
      `SELECT ${selectTransfer} FROM transactions WHERE id = $1 FOR UPDATE`,
      [input.transactionId],
    );
    const transaction = result.rows[0];
    if (!transaction || transaction.kind !== 'momo_to_momo') {
      await client.query('COMMIT');
      return 'not_pending';
    }
    if (transaction.status === 'pending' && transaction.step === 'paying_out') {
      await client.query('COMMIT');
      return 'already_transitioned';
    }
    if (transaction.status !== 'pending' || transaction.step !== 'collecting') {
      await client.query('COMMIT');
      return 'not_pending';
    }
    const gross = BigInt(transaction.amount_xaf) + BigInt(transaction.fee_xaf);
    if (input.amountXaf !== gross) {
      await client.query(
        `UPDATE transactions SET error_code = 'AMOUNT_MISMATCH', updated_at = now() WHERE id = $1`,
        [transaction.id],
      );
      await client.query('COMMIT');
      return 'amount_mismatch';
    }
    const float = await getSystemAccount(client, `float_${input.operator}`);
    const suspense = await getSystemAccount(client, 'suspense');
    await postEntries(client, transaction.id, [
      { accountId: float.id, amountXaf: -gross },
      { accountId: suspense.id, amountXaf: gross },
    ]);
    await client.query(
      `UPDATE transactions SET step = 'paying_out', collect_rail_reference = COALESCE(collect_rail_reference, $2),
        rail_reference = COALESCE(rail_reference, $2), collect_network = $3, error_code = NULL, updated_at = now()
       WHERE id = $1`,
      [transaction.id, input.railReference, input.operator],
    );
    await client.query('COMMIT');
    return 'transitioned';
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

export async function settleTransferPayout(
  pool: Pool,
  input: { transactionId: string; railReference: string; amountXaf: bigint },
): Promise<TransferAdvanceResult> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await client.query<TransferRow>(
      `SELECT ${selectTransfer} FROM transactions WHERE id = $1 FOR UPDATE`,
      [input.transactionId],
    );
    const tx = result.rows[0];
    if (!tx || (tx.kind !== 'momo_payout' && tx.kind !== 'withdrawal' && tx.kind !== 'momo_to_momo')) {
      await client.query('COMMIT');
      return 'already_done';
    }
    if (tx.status === 'success' || tx.status === 'failed') {
      await client.query('COMMIT');
      return 'already_done';
    }
    if (tx.step !== 'paying_out') {
      await client.query('COMMIT');
      return 'pending';
    }
    const amount = BigInt(tx.amount_xaf);
    if (input.amountXaf !== amount) {
      await client.query(
        `UPDATE transactions SET error_code = 'AMOUNT_MISMATCH', updated_at = now() WHERE id = $1`,
        [tx.id],
      );
      await client.query('COMMIT');
      return 'pending';
    }
    if (tx.network !== 'mtn' && tx.network !== 'orange') throw new Error('Transfer has no destination operator.');
    const suspense = await getSystemAccount(client, 'suspense');
    const float = await getSystemAccount(client, `float_${tx.network}`);
    const fees = await getSystemAccount(client, 'fee_revenue');
    const total = amount + BigInt(tx.fee_xaf);
    await postEntries(client, tx.id, [
      { accountId: suspense.id, amountXaf: -total },
      { accountId: float.id, amountXaf: amount },
      { accountId: fees.id, amountXaf: BigInt(tx.fee_xaf) },
    ]);
    await client.query(
      `UPDATE transactions SET status = 'success', step = 'completed', rail_reference = COALESCE(rail_reference, $2),
        payout_rail_reference = COALESCE(payout_rail_reference, $2), error_code = NULL, updated_at = now()
       WHERE id = $1`,
      [tx.id, input.railReference],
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

export async function refundTransfer(pool: Pool, transactionId: string, errorCode: string): Promise<TransferAdvanceResult> {
  const client = await pool.connect();
  try {
    await client.query('BEGIN');
    const result = await client.query<TransferRow>(
      `SELECT ${selectTransfer} FROM transactions WHERE id = $1 FOR UPDATE`,
      [transactionId],
    );
    const tx = result.rows[0];
    if (!tx || (tx.kind !== 'momo_payout' && tx.kind !== 'withdrawal' && tx.kind !== 'momo_to_momo')) {
      await client.query('COMMIT');
      return 'already_done';
    }
    if (tx.status !== 'pending') {
      await client.query('COMMIT');
      return 'already_done';
    }
    const refundId = randomUUID();
    const refundReference = reference();
    const total = BigInt(tx.amount_xaf) + BigInt(tx.fee_xaf);
    await client.query(
      `INSERT INTO transactions
         (id, reference, user_id, kind, status, step, amount_xaf, fee_xaf, related_transaction_id,
          counterparty, counterparty_phone, network)
       VALUES ($1, $2, $3, 'refund', 'success', 'completed', $4::bigint, 0, $5, $6, $7, 'wallet')`,
      [refundId, refundReference, tx.user_id, total.toString(), tx.id, tx.counterparty, tx.counterparty_phone],
    );
    const suspense = await getSystemAccount(client, 'suspense');
    const wallet = await getWallet(client, tx.user_id);
    await postEntries(client, refundId, [
      { accountId: suspense.id, amountXaf: -total },
      { accountId: wallet.id, amountXaf: total },
    ]);
    await client.query(
      `UPDATE transactions SET status = 'failed', step = 'failed', error_code = $2, updated_at = now()
       WHERE id = $1`,
      [tx.id, errorCode.slice(0, 64)],
    );
    await client.query('COMMIT');
    return 'failed';
  } catch (error) {
    await client.query('ROLLBACK').catch(() => undefined);
    throw error;
  } finally {
    client.release();
  }
}

export async function loadTransfer(pool: Pool, transactionId: string): Promise<TransferRow | null> {
  const result = await pool.query<TransferRow>(`SELECT ${selectTransfer} FROM transactions WHERE id = $1`, [transactionId]);
  return result.rows[0] ?? null;
}

export async function startTransferRailAction(
  pool: Pool,
  rail: MoneyRail,
  transaction: TransferRow,
  _input?: Pick<TransferInput, 'recipientPhone' | 'payerPhone' | 'payWith'>,
): Promise<void> {
  if (transaction.status !== 'pending') return;
  if (transaction.kind === 'momo_payout' || transaction.kind === 'withdrawal') {
    if (!transaction.counterparty_phone) throw new Error('Transfer has no recipient phone.');
    if (transaction.payout_rail_reference || transaction.error_code) return;
    await markTransferUncertain(pool, transaction.id);
    await callPayout(pool, rail, transaction, transaction.counterparty_phone, transaction.reference);
    return;
  }
  if (transaction.kind !== 'momo_to_momo') return;
  if (transaction.step === 'collecting' && !transaction.collect_rail_reference && !transaction.error_code) {
    if (!transaction.payer_phone || !transaction.counterparty_phone) throw new Error('Transfer payer or recipient phone is missing.');
    try {
      await markTransferUncertain(pool, transaction.id);
      const result = await rail.collect({
        amount: BigInt(transaction.amount_xaf) + BigInt(transaction.fee_xaf),
        phone: transaction.payer_phone,
        description: 'LBPay Lite MoMo transfer',
        externalReference: `${transaction.reference}-COLLECT`,
      });
      await saveTransferRailReference(pool, transaction.id, 'collect', result.railReference, result.operator, result.ussdHint);
    } catch (error) {
      if (error instanceof RailRejectedError) await failTransfer(pool, transaction.id, error.errorCode);
      else if (error instanceof RailPendingError) await markTransferUncertain(pool, transaction.id);
      else throw error;
      return;
    }
  }
  const latest = await loadTransfer(pool, transaction.id);
  if (!latest) throw new Error('Transfer transaction disappeared.');
  await reconcileTransfer(pool, rail, latest);
}

export async function reconcileTransfer(pool: Pool, rail: MoneyRail, transaction: TransferRow): Promise<TransferAdvanceResult> {
  if (transaction.status !== 'pending') return 'already_done';
  if (transaction.kind === 'momo_payout' || transaction.kind === 'withdrawal') {
    let railReference = transaction.payout_rail_reference ?? transaction.rail_reference;
    if (!railReference && rail.lookupByExternalReference) {
      const found = await rail.lookupByExternalReference(transaction.reference).catch(() => null);
      if (found) {
        railReference = found.railReference;
        await saveTransferRailReference(pool, transaction.id, 'payout', railReference);
      }
    }
    if (!railReference) {
      if (!transaction.error_code && transaction.counterparty_phone) {
        await callPayout(pool, rail, transaction, transaction.counterparty_phone, transaction.reference);
        const latest = await loadTransfer(pool, transaction.id);
        return latest?.status === 'success' ? 'settled' : latest?.status === 'failed' ? 'failed' : 'pending';
      }
      return 'pending';
    }
    return reconcilePayout(pool, rail, transaction, railReference);
  }
  if (transaction.kind !== 'momo_to_momo') return 'already_done';
  if (transaction.step === 'collecting') {
    let collectReference = transaction.collect_rail_reference;
    if (!collectReference && rail.lookupByExternalReference) {
      const found = await rail.lookupByExternalReference(`${transaction.reference}-COLLECT`).catch(() => null);
      if (found) {
        collectReference = found.railReference;
        await saveTransferRailReference(pool, transaction.id, 'collect', collectReference, transaction.collect_network ?? undefined);
      }
    }
    if (!collectReference) {
      if (transaction.error_code) return 'pending';
      try {
        await markTransferUncertain(pool, transaction.id);
        const collected = await rail.collect({
          amount: BigInt(transaction.amount_xaf) + BigInt(transaction.fee_xaf),
          phone: transaction.payer_phone!,
          description: 'LBPay Lite MoMo transfer',
          externalReference: `${transaction.reference}-COLLECT`,
        });
        await saveTransferRailReference(pool, transaction.id, 'collect', collected.railReference, collected.operator, collected.ussdHint);
      } catch (error) {
        if (error instanceof RailRejectedError) await failMomoCollection(pool, transaction.id, error.errorCode);
        else if (error instanceof RailPendingError) await markTransferUncertain(pool, transaction.id);
        return 'pending';
      }
      const latest = await loadTransfer(pool, transaction.id);
      return latest ? reconcileTransfer(pool, rail, latest) : 'pending';
    }
    let status;
    try {
      status = await rail.status(collectReference);
    } catch {
      return 'pending';
    }
    if (status.status === 'failed') {
      await failMomoCollection(pool, transaction.id, status.errorCode ?? 'COLLECT_FAILED');
      return 'failed';
    }
    if (status.status !== 'success' || status.amount === undefined) return 'pending';
    const operator = status.operator ?? transaction.collect_network;
    if (operator !== 'mtn' && operator !== 'orange') return 'pending';
    const transition = await recordMomoCollection(pool, {
      transactionId: transaction.id,
      railReference: collectReference,
      amountXaf: status.amount,
      operator,
    });
    if (transition === 'amount_mismatch') return 'pending';
    if (transition !== 'transitioned') return 'pending';
    const latest = await loadTransfer(pool, transaction.id);
    if (!latest) return 'pending';
    await callPayout(pool, rail, latest, latest.counterparty_phone!, `${latest.reference}-PAYOUT`);
    return (await loadTransfer(pool, transaction.id))?.status === 'success' ? 'settled' : 'pending';
  }
  if (transaction.step === 'paying_out') {
    let payoutReference = transaction.payout_rail_reference;
    if (!payoutReference && rail.lookupByExternalReference) {
      const found = await rail.lookupByExternalReference(`${transaction.reference}-PAYOUT`).catch(() => null);
      if (found) {
        payoutReference = found.railReference;
        await saveTransferRailReference(pool, transaction.id, 'payout', payoutReference);
      }
    }
    if (!payoutReference) {
      if (!transaction.error_code && transaction.counterparty_phone) {
        const externalReference = `${transaction.reference}-PAYOUT`;
        await callPayout(pool, rail, transaction, transaction.counterparty_phone, externalReference);
        const latest = await loadTransfer(pool, transaction.id);
        return latest?.status === 'success' ? 'settled' : latest?.status === 'failed' ? 'failed' : 'pending';
      }
      return 'pending';
    }
    return reconcilePayout(pool, rail, transaction, payoutReference);
  }
  return 'pending';
}

async function callPayout(
  pool: Pool,
  rail: MoneyRail,
  transaction: TransferRow,
  phone: string,
  externalReference: string,
): Promise<void> {
  try {
    await markTransferUncertain(pool, transaction.id);
    const payout = await rail.payout({
      amount: BigInt(transaction.amount_xaf),
      phone,
      description: 'LBPay Lite transfer payout',
      externalReference,
    });
    await saveTransferRailReference(pool, transaction.id, 'payout', payout.railReference);
    const latest = await loadTransfer(pool, transaction.id);
    if (latest) await reconcileTransfer(pool, rail, latest);
  } catch (error) {
    if (error instanceof RailRejectedError) await refundTransfer(pool, transaction.id, error.errorCode);
    else if (error instanceof RailPendingError) await markTransferUncertain(pool, transaction.id);
    else throw error;
  }
}

async function reconcilePayout(
  pool: Pool,
  rail: MoneyRail,
  transaction: TransferRow,
  railReference: string,
): Promise<TransferAdvanceResult> {
  let status;
  try {
    status = await rail.status(railReference);
  } catch {
    return 'pending';
  }
  if (status.status === 'failed') {
    return refundTransfer(pool, transaction.id, status.errorCode ?? 'PAYOUT_FAILED');
  }
  if (status.status !== 'success' || status.amount === undefined) return 'pending';
  return settleTransferPayout(pool, {
    transactionId: transaction.id,
    railReference,
    amountXaf: status.amount,
  });
}

export async function handleTransferWebhook(pool: Pool, webhook: WebhookResult): Promise<void> {
  const match = webhook.externalReference.match(/^(TXN_[A-Za-z0-9]{10})(?:-(COLLECT|PAYOUT))?$/);
  if (!match) throw new ApiError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');
  const phase = match[2]?.toLowerCase();
  const result = await pool.query<TransferRow>(
    `SELECT ${selectTransfer} FROM transactions WHERE reference = $1 AND kind IN ('momo_payout', 'withdrawal', 'momo_to_momo')`,
    [match[1]],
  );
  const tx = result.rows[0];
  if (!tx) throw new ApiError(404, 'TRANSACTION_NOT_FOUND', 'Transaction not found.');

  if (tx.kind === 'momo_to_momo' && phase === 'collect') {
    if (webhook.status === 'failed') {
      await failMomoCollection(pool, tx.id, 'COLLECT_FAILED');
    } else if (webhook.status === 'success') {
      const operator = webhook.operator ?? tx.collect_network;
      if (operator !== 'mtn' && operator !== 'orange') return;
      const transition = await recordMomoCollection(pool, {
        transactionId: tx.id,
        railReference: webhook.railReference,
        amountXaf: webhook.amount,
        operator,
      });
      // The reconciliation worker starts the payout after this durable state transition.
    }
    return;
  }
  if (webhook.status === 'failed') {
    await refundTransfer(pool, tx.id, 'PAYOUT_FAILED');
  } else if (webhook.status === 'success') {
    await settleTransferPayout(pool, {
      transactionId: tx.id,
      railReference: webhook.railReference,
      amountXaf: webhook.amount,
    });
  }
}

export function mapTransferError(error: unknown): ApiError | undefined {
  if (error instanceof LedgerError && error.code === 'INSUFFICIENT_FUNDS') {
    return new ApiError(409, 'INSUFFICIENT_FUNDS', 'Your wallet balance is too low.');
  }
  return undefined;
}

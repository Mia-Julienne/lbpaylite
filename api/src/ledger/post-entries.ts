import type { PoolClient } from 'pg';

export interface LedgerEntryInput {
  accountId: string;
  amountXaf: bigint;
}

interface LockedAccount {
  id: string;
  kind: string;
  balance_xaf: string;
}

export class LedgerError extends Error {
  constructor(
    public readonly code: 'UNBALANCED_ENTRIES' | 'ACCOUNT_NOT_FOUND' | 'INSUFFICIENT_FUNDS',
    message: string,
  ) {
    super(message);
    this.name = 'LedgerError';
  }
}

/**
 * Posts a balanced set of entries and updates account balances.
 * The caller must run this function on a PoolClient inside BEGIN/COMMIT.
 */
export async function postEntries(
  client: PoolClient,
  transactionId: string,
  entries: readonly LedgerEntryInput[],
): Promise<void> {
  if (entries.length === 0 || entries.some((entry) => typeof entry.amountXaf !== 'bigint')) {
    throw new LedgerError('UNBALANCED_ENTRIES', 'Ledger entries must contain bigint amounts.');
  }

  const total = entries.reduce((sum, entry) => sum + entry.amountXaf, 0n);
  if (total !== 0n) {
    throw new LedgerError('UNBALANCED_ENTRIES', 'Ledger entries must sum to exactly zero XAF.');
  }

  const changes = new Map<string, bigint>();
  for (const entry of entries) {
    changes.set(entry.accountId, (changes.get(entry.accountId) ?? 0n) + entry.amountXaf);
  }
  const accountIds = [...changes.keys()].sort();
  const locked = await client.query<LockedAccount>(
    `SELECT id, kind, balance_xaf::text
       FROM accounts
      WHERE id = ANY($1::uuid[])
      ORDER BY id
      FOR UPDATE`,
    [accountIds],
  );

  if (locked.rows.length !== accountIds.length) {
    const foundIds = new Set(locked.rows.map((row) => row.id));
    const missing = accountIds.find((id) => !foundIds.has(id));
    throw new LedgerError('ACCOUNT_NOT_FOUND', `Ledger account ${missing ?? 'unknown'} does not exist.`);
  }

  const nextBalances = locked.rows.map((account) => {
    const balance = BigInt(account.balance_xaf) + (changes.get(account.id) ?? 0n);
    if ((account.kind === 'wallet' || account.kind === 'savings_pot') && balance < 0n) {
      throw new LedgerError('INSUFFICIENT_FUNDS', `Account ${account.id} has insufficient funds.`);
    }
    return { id: account.id, balance };
  });

  for (const account of nextBalances) {
    await client.query(
      'UPDATE accounts SET balance_xaf = $2::bigint, updated_at = now() WHERE id = $1',
      [account.id, account.balance.toString()],
    );
  }

  for (const entry of entries) {
    await client.query(
      `INSERT INTO ledger_entries (transaction_id, account_id, amount_xaf)
       VALUES ($1, $2, $3::bigint)`,
      [transactionId, entry.accountId, entry.amountXaf.toString()],
    );
  }
}

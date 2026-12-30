CREATE TABLE users (
  id uuid PRIMARY KEY,
  email text UNIQUE,
  phone text NOT NULL UNIQUE CHECK (phone ~ '^237[0-9]{9}$'),
  handle text NOT NULL UNIQUE,
  display_name text,
  password_hash text,
  pin_hash text,
  pin_failed_count integer NOT NULL DEFAULT 0 CHECK (pin_failed_count >= 0),
  pin_locked_until timestamptz,
  kyc_level integer NOT NULL DEFAULT 0 CHECK (kyc_level >= 0),
  email_verified boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE accounts (
  id uuid PRIMARY KEY,
  owner_user_id uuid REFERENCES users(id),
  kind text NOT NULL CHECK (
    kind IN (
      'wallet', 'savings_pot', 'fee_revenue', 'penalty_revenue',
      'float_mtn', 'float_orange', 'suspense'
    )
  ),
  balance_xaf bigint NOT NULL DEFAULT 0,
  updated_at timestamptz NOT NULL DEFAULT now(),
  CHECK (kind NOT IN ('wallet', 'savings_pot') OR balance_xaf >= 0)
);

CREATE TABLE transactions (
  id uuid PRIMARY KEY,
  reference text NOT NULL UNIQUE CHECK (reference ~ '^TXN_[A-Za-z0-9]{10}$'),
  user_id uuid NOT NULL REFERENCES users(id),
  kind text NOT NULL CHECK (
    kind IN (
      'deposit', 'withdrawal', 'wallet_transfer', 'momo_payout',
      'momo_to_momo', 'pot_deposit', 'pot_collect', 'pot_quit',
      'pot_penalty', 'refund'
    )
  ),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending', 'success', 'failed')),
  step text,
  amount_xaf bigint NOT NULL CHECK (amount_xaf > 0),
  fee_xaf bigint NOT NULL DEFAULT 0 CHECK (fee_xaf >= 0),
  counterparty text,
  counterparty_phone text,
  network text CHECK (network IN ('mtn', 'orange', 'wallet')),
  rail_reference text,
  idempotency_key text,
  error_code text,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  server_seq bigint GENERATED ALWAYS AS IDENTITY UNIQUE,
  UNIQUE (user_id, idempotency_key)
);

CREATE TABLE ledger_entries (
  id bigserial PRIMARY KEY,
  transaction_id uuid NOT NULL REFERENCES transactions(id),
  account_id uuid NOT NULL REFERENCES accounts(id),
  amount_xaf bigint NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE otp_codes (
  email text PRIMARY KEY,
  code_hash text NOT NULL,
  expires_at timestamptz NOT NULL,
  attempts integer NOT NULL DEFAULT 0 CHECK (attempts >= 0)
);

CREATE TABLE webhook_events (
  id text PRIMARY KEY,
  received_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX transactions_user_server_seq_idx ON transactions(user_id, server_seq);
CREATE INDEX ledger_entries_transaction_id_idx ON ledger_entries(transaction_id);
CREATE INDEX accounts_owner_kind_idx ON accounts(owner_user_id, kind);
CREATE UNIQUE INDEX accounts_one_wallet_per_user_idx
  ON accounts(owner_user_id)
  WHERE kind = 'wallet' AND owner_user_id IS NOT NULL;

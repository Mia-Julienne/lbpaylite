CREATE TABLE savings_pots (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id),
  name text NOT NULL,
  goal_xaf bigint NOT NULL CHECK (goal_xaf > 0),
  rhythm text NOT NULL CHECK (rhythm IN ('daily', 'weekly', 'monthly')),
  amount_xaf bigint NOT NULL CHECK (amount_xaf > 0),
  penalty_pct integer NOT NULL CHECK (penalty_pct BETWEEN 1 AND 25),
  auto_save boolean NOT NULL DEFAULT false,
  next_due_at timestamptz NOT NULL,
  streak integer NOT NULL DEFAULT 0 CHECK (streak >= 0),
  best_streak integer NOT NULL DEFAULT 0 CHECK (best_streak >= streak),
  status text NOT NULL DEFAULT 'active' CHECK (status IN ('active', 'completed', 'closed')),
  account_id uuid NOT NULL UNIQUE REFERENCES accounts(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  server_seq bigint GENERATED ALWAYS AS IDENTITY UNIQUE
);

CREATE TABLE pot_events (
  id uuid PRIMARY KEY,
  pot_id uuid NOT NULL REFERENCES savings_pots(id),
  type text NOT NULL CHECK (type IN ('deposit', 'auto_save', 'missed', 'penalty', 'collect', 'quit')),
  amount_xaf bigint NOT NULL CHECK (amount_xaf >= 0),
  transaction_id uuid REFERENCES transactions(id),
  created_at timestamptz NOT NULL DEFAULT now(),
  server_seq bigint GENERATED ALWAYS AS IDENTITY UNIQUE
);

CREATE INDEX savings_pots_user_server_seq_idx ON savings_pots(user_id, server_seq);
CREATE INDEX savings_pots_due_idx ON savings_pots(next_due_at, id) WHERE status = 'active';
CREATE INDEX pot_events_pot_server_seq_idx ON pot_events(pot_id, server_seq);
CREATE INDEX pot_events_transaction_id_idx ON pot_events(transaction_id);

ALTER TABLE transactions ADD COLUMN savings_pot_id uuid REFERENCES savings_pots(id);
CREATE INDEX transactions_savings_pot_id_idx ON transactions(savings_pot_id);

INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
SELECT gen_random_uuid(), NULL, 'penalty_revenue', 0
 WHERE NOT EXISTS (
   SELECT 1 FROM accounts WHERE owner_user_id IS NULL AND kind = 'penalty_revenue'
 );

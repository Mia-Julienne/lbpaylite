CREATE SEQUENCE server_seq_global_seq START WITH 1;

ALTER TABLE transactions ALTER COLUMN server_seq DROP IDENTITY IF EXISTS;
ALTER TABLE savings_pots ALTER COLUMN server_seq DROP IDENTITY IF EXISTS;
ALTER TABLE pot_events ALTER COLUMN server_seq DROP IDENTITY IF EXISTS;
ALTER TABLE transactions ALTER COLUMN server_seq DROP DEFAULT;
ALTER TABLE savings_pots ALTER COLUMN server_seq DROP DEFAULT;
ALTER TABLE pot_events ALTER COLUMN server_seq DROP DEFAULT;
ALTER TABLE accounts ADD COLUMN server_seq bigint;

UPDATE transactions SET server_seq = nextval('server_seq_global_seq');
UPDATE savings_pots SET server_seq = nextval('server_seq_global_seq');
UPDATE pot_events SET server_seq = nextval('server_seq_global_seq');
UPDATE accounts SET server_seq = nextval('server_seq_global_seq');

ALTER TABLE transactions ALTER COLUMN server_seq SET DEFAULT nextval('server_seq_global_seq');
ALTER TABLE savings_pots ALTER COLUMN server_seq SET DEFAULT nextval('server_seq_global_seq');
ALTER TABLE pot_events ALTER COLUMN server_seq SET DEFAULT nextval('server_seq_global_seq');
ALTER TABLE accounts ALTER COLUMN server_seq SET DEFAULT nextval('server_seq_global_seq');
ALTER TABLE accounts ALTER COLUMN server_seq SET NOT NULL;
ALTER TABLE accounts ADD CONSTRAINT accounts_server_seq_unique UNIQUE (server_seq);

CREATE TABLE pay_links (
  id uuid PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES users(id),
  url text NOT NULL,
  title text,
  amount_xaf bigint CHECK (amount_xaf IS NULL OR amount_xaf > 0),
  sync_state text NOT NULL DEFAULT 'synced' CHECK (sync_state IN ('pending', 'synced', 'failed')),
  created_at timestamptz NOT NULL DEFAULT now(),
  server_seq bigint NOT NULL DEFAULT nextval('server_seq_global_seq') UNIQUE
);

CREATE TABLE sync_ops (
  user_id uuid NOT NULL REFERENCES users(id),
  client_op_id uuid NOT NULL,
  kind text NOT NULL,
  request_hash text NOT NULL,
  result jsonb NOT NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, client_op_id)
);

CREATE INDEX pay_links_user_server_seq_idx ON pay_links(user_id, server_seq);
CREATE INDEX sync_ops_user_created_at_idx ON sync_ops(user_id, created_at DESC);

CREATE OR REPLACE FUNCTION bump_global_server_seq() RETURNS trigger
LANGUAGE plpgsql AS $$
BEGIN
  NEW.server_seq := nextval('server_seq_global_seq');
  RETURN NEW;
END;
$$;

CREATE TRIGGER accounts_bump_server_seq BEFORE UPDATE ON accounts
  FOR EACH ROW EXECUTE FUNCTION bump_global_server_seq();
CREATE TRIGGER transactions_bump_server_seq BEFORE UPDATE ON transactions
  FOR EACH ROW EXECUTE FUNCTION bump_global_server_seq();
CREATE TRIGGER savings_pots_bump_server_seq BEFORE UPDATE ON savings_pots
  FOR EACH ROW EXECUTE FUNCTION bump_global_server_seq();
CREATE TRIGGER pot_events_bump_server_seq BEFORE UPDATE ON pot_events
  FOR EACH ROW EXECUTE FUNCTION bump_global_server_seq();
CREATE TRIGGER pay_links_bump_server_seq BEFORE UPDATE ON pay_links
  FOR EACH ROW EXECUTE FUNCTION bump_global_server_seq();

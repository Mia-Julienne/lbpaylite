ALTER TABLE transactions
  ADD COLUMN IF NOT EXISTS related_transaction_id uuid REFERENCES transactions(id),
  ADD COLUMN IF NOT EXISTS collect_rail_reference text,
  ADD COLUMN IF NOT EXISTS payout_rail_reference text,
  ADD COLUMN IF NOT EXISTS payer_phone text,
  ADD COLUMN IF NOT EXISTS collect_network text CHECK (collect_network IN ('mtn', 'orange'));

INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
SELECT gen_random_uuid(), NULL, 'suspense', 0
 WHERE NOT EXISTS (
   SELECT 1 FROM accounts WHERE owner_user_id IS NULL AND kind = 'suspense'
 );

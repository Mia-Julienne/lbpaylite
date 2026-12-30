ALTER TABLE transactions ADD COLUMN IF NOT EXISTS ussd_hint text;

CREATE UNIQUE INDEX IF NOT EXISTS accounts_one_system_account_per_kind_idx
  ON accounts (kind)
  WHERE owner_user_id IS NULL
    AND kind IN ('fee_revenue', 'penalty_revenue', 'float_mtn', 'float_orange', 'suspense');

INSERT INTO accounts (id, owner_user_id, kind, balance_xaf)
SELECT gen_random_uuid(), NULL, required.kind, 0
  FROM (VALUES ('fee_revenue'), ('float_mtn'), ('float_orange')) AS required(kind)
 WHERE NOT EXISTS (
   SELECT 1 FROM accounts existing
    WHERE existing.owner_user_id IS NULL AND existing.kind = required.kind
 );

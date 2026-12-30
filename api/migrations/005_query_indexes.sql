-- Keep the sync balance lookup selective while walking the global cursor.
CREATE INDEX accounts_owner_kind_server_seq_idx
  ON accounts(owner_user_id, kind, server_seq);

-- Existing indexes used by the transaction and sync change-feed queries:
-- transactions_user_server_seq_idx, pay_links_user_server_seq_idx,
-- savings_pots_user_server_seq_idx, and pot_events_pot_server_seq_idx.

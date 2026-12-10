-- Perubahan akun berurutan, tombstone permanen dan receipt untuk retry offline.
CREATE TABLE account_sync_records (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL CHECK (kind IN ('history', 'profile')),
    record_key TEXT NOT NULL,
    payload TEXT,
    deleted INTEGER NOT NULL DEFAULT 0 CHECK (deleted IN (0,1)),
    revision INTEGER NOT NULL,
    PRIMARY KEY (user_id, kind, record_key)
);
CREATE TABLE account_sync_events (
    revision INTEGER PRIMARY KEY AUTOINCREMENT,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    kind TEXT NOT NULL,
    record_key TEXT NOT NULL,
    payload TEXT,
    deleted INTEGER NOT NULL DEFAULT 0
);
CREATE INDEX idx_account_sync_events_user ON account_sync_events(user_id, revision);
CREATE TABLE account_sync_receipts (
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    operation_id TEXT NOT NULL,
    request_hash TEXT NOT NULL,
    PRIMARY KEY (user_id, operation_id)
);
ALTER TABLE history ADD COLUMN client_id TEXT;
CREATE UNIQUE INDEX idx_history_client_id ON history(user_id, client_id) WHERE client_id IS NOT NULL;

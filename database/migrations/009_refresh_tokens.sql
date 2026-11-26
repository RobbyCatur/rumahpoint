-- 009_refresh_tokens: sisi server dari refresh token (TTL 7 hari, rotasi + reuse
-- detection). Token opaque 256-bit; yang disimpan hanya SHA-256-nya (token_hash),
-- sehingga kebocoran DB tidak menghasilkan token yang bisa dipakai.
-- family_id = satu sesi perangkat. Saat rotasi, baris lama diisi revoked_at dan
-- baris baru memakai family_id yang sama. Bila token yang sudah revoked dipakai
-- lagi, seluruh family dicabut (patokan pencabutan ada di sini, bukan di JWT).
-- ON DELETE CASCADE: akun dihapus -> token ikut hilang.
CREATE TABLE IF NOT EXISTS refresh_tokens (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash TEXT NOT NULL UNIQUE,
    family_id TEXT NOT NULL,
    user_agent TEXT,
    ip_hint TEXT,
    expires_at TEXT NOT NULL,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    revoked_at TEXT
);

CREATE INDEX IF NOT EXISTS idx_refresh_user ON refresh_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_refresh_family ON refresh_tokens(family_id);
CREATE INDEX IF NOT EXISTS idx_refresh_expiry ON refresh_tokens(expires_at);

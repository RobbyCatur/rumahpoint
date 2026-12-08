-- 012_verifikasi_email_google: verifikasi email saat daftar, reset sandi lewat
-- kode email, dan identitas Google Sign-In.
--
-- email_verified_at: akun lama dianggap sudah terverifikasi supaya migrasi tidak
-- mengunci pengguna yang sudah ada. Akun baru dari /auth/register dibiarkan NULL
-- sampai kode email dikonfirmasi.
-- google_sub: klaim `sub` dari Google, bukan email, agar penggantian email di
-- Google tidak memutus identitas.
-- kode_email: hanya hash HMAC kode 6 digit yang disimpan; kode asli tidak pernah
-- masuk database maupun log.
ALTER TABLE users ADD COLUMN email_verified_at TEXT;
ALTER TABLE users ADD COLUMN google_sub TEXT;

UPDATE users
SET email_verified_at = COALESCE(email_verified_at, created_at)
WHERE email_verified_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub
    ON users(google_sub)
    WHERE google_sub IS NOT NULL;

CREATE TABLE IF NOT EXISTS kode_email (
    id INTEGER PRIMARY KEY,
    email TEXT NOT NULL COLLATE NOCASE,
    purpose TEXT NOT NULL CHECK (purpose IN ('daftar', 'lupa_sandi')),
    code_hash TEXT NOT NULL,
    expires_at TEXT NOT NULL,
    attempts INTEGER NOT NULL DEFAULT 0 CHECK (attempts >= 0),
    used_at TEXT,
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    request_ip TEXT
);

CREATE INDEX IF NOT EXISTS idx_kode_email_lookup
    ON kode_email(email, purpose, used_at, expires_at);

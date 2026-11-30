-- 011_auth_lanjutan: pembatas percobaan (rate-limit) + jejak sinyal perangkat.
--
-- percobaan_auth = fixed window per kunci (mis. "login:email@x" / "login-ip:1.2.3.4").
-- Disimpan di DB, bukan memori proses, karena VPS menjalankan 2 worker gunicorn:
-- limiter in-memory per-worker hanya membagi dua batas, bukan menegakkannya.
--
-- refresh_tokens.user_agent/ip_hint tetap berarti "sinyal pertama family"; dua kolom
-- baru mencatat sinyal terakhir saat rotasi, sehingga /auth/sessions dan /stats bisa
-- melaporkan sesi yang pindah perangkat/jaringan tanpa memutus sesi yang sah.
CREATE TABLE IF NOT EXISTS percobaan_auth (
    kunci TEXT PRIMARY KEY,
    mulai INTEGER NOT NULL,
    jumlah INTEGER NOT NULL CHECK (jumlah > 0)
);

CREATE INDEX IF NOT EXISTS idx_percobaan_mulai ON percobaan_auth(mulai);

ALTER TABLE refresh_tokens ADD COLUMN user_agent_terakhir TEXT;
ALTER TABLE refresh_tokens ADD COLUMN ip_terakhir TEXT;
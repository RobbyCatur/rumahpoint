-- 008_users: akun aplikasi (Fase 2 auth JWT hybrid, docs/RENCANA-EKSEKUSI.md §3).
-- password_hash ditulis oleh werkzeug.security lewat database/auth.py — kolom ini
-- tidak pernah boleh diisi teks polos.
-- Email dan username memakai COLLATE NOCASE supaya 'A@x.id' dan 'a@x.id' dianggap
-- satu akun (UNIQUE berlaku pada perbandingan tidak peka huruf besar-kecil).
-- role 'admin' memberi hak CRUD `properti` + GET /stats; is_active=0 memblokir login
-- dan refresh tanpa menghapus baris (audit tetap ada).
CREATE TABLE IF NOT EXISTS users (
    id INTEGER PRIMARY KEY,
    username TEXT NOT NULL UNIQUE COLLATE NOCASE,
    email TEXT NOT NULL UNIQUE COLLATE NOCASE,
    password_hash TEXT NOT NULL CHECK (length(password_hash) >= 11),
    role TEXT NOT NULL DEFAULT 'user' CHECK (role IN ('user', 'admin')),
    is_active INTEGER NOT NULL DEFAULT 1 CHECK (is_active IN (0, 1)),
    created_at TEXT NOT NULL DEFAULT (datetime('now')),
    last_login_at TEXT
);

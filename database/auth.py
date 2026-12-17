"""
Rumah Point - Autentikasi di atas SQLite (Fase 2, docs/RENCANA-EKSEKUSI.md §3 & §5).

Satu implementasi dipakai bersama oleh CLI ini dan oleh `web/app.py` (endpoint
/auth/* dan /history), supaya aturan hash, TTL, dan rotasi tidak berbeda pendapat.

Keputusan dependensi:
- Password: `werkzeug.security` (scrypt) - werkzeug sudah ikut Flask, jadi
  `web/requirements.txt` tetap flask + flask-cors dan VPS tidak perlu pip install baru.
- Access token: JWT HS256 dirakit dengan stdlib (hmac/base64/json), TANPA PyJWT.
  Klaim: sub=user_id, role, iat, exp. TTL 15 menit - kalau token bocor, umur
  pakainya pendek dan tidak ada yang perlu dicabut (stateless).
- Refresh token: opaque 256-bit, TTL 7 hari, disimpan sebagai SHA-256 di
  `refresh_tokens`. Rotasi + reuse detection (cabut satu family) ada di sini,
  bukan di JWT.

Jalankan:
  python database/auth.py daftar
  python database/auth.py bootstrap-admin      # dari env ADMIN_EMAIL/USERNAME/PASSWORD
  python database/auth.py ganti-sandi EMAIL
Env: RP_DB (path DB), JWT_SECRET (secret signature).
"""
import argparse
import base64
import hashlib
import hmac
import json
import os
import re
import secrets
import sqlite3
import sys
from datetime import datetime, timedelta, timezone

from werkzeug.security import check_password_hash, generate_password_hash

BASE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_DB = os.path.join(BASE, "properti.db")
SECRET_FILE = os.path.join(BASE, ".jwt_secret")

TTL_AKSES_DETIK = 15 * 60
TTL_REFRESH_DETIK = 7 * 24 * 3600
TTL_KODE_EMAIL_DETIK = 10 * 60
MAKS_PERCOBAAN_KODE = 5
PANJANG_MIN_SANDI = 8

# (maks percobaan, jendela detik) - dipakai web/app.py untuk 429.
BATAS_LOGIN_EMAIL = (5, 15 * 60)
BATAS_LOGIN_IP = (20, 15 * 60)
BATAS_DAFTAR_IP = (5, 60 * 60)
BATAS_REFRESH_IP = (60, 15 * 60)
BATAS_KIRIM_KODE_EMAIL = (5, 60 * 60)
BATAS_KIRIM_KODE_IP = (20, 60 * 60)
BATAS_VERIFIKASI_EMAIL = (10, 15 * 60)
BATAS_VERIFIKASI_IP = (30, 15 * 60)
BATAS_LUPA_EMAIL = (5, 60 * 60)
BATAS_LUPA_IP = (20, 60 * 60)
BATAS_GOOGLE_IP = (30, 15 * 60)

# 'YYYY-MM-DD HH:MM:SS' seperti keluaran datetime('now') SQLite (UTC),
# sehingga perbandingan kedaluarsa bisa dilakukan di Python maupun SQL.
FORMAT_WAKTU = "%Y-%m-%d %H:%M:%S"

RE_EMAIL = re.compile(r"^[^@\s]+@[^@\s]+\.[^@\s]{2,}$")
RE_USERNAME = re.compile(r"^[A-Za-z0-9._-]{3,30}$")


def koneksi(db_path=None):
    con = sqlite3.connect(db_path or os.getenv("RP_DB", DEFAULT_DB))
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys=ON")
    return con


def waktu_now():
    return datetime.now(timezone.utc).replace(tzinfo=None)


def epoch_now():
    """Epoch UTC sungguhan. `waktu_now().timestamp()` salah: naive datetime dibaca
    sebagai zona waktu lokal, jadi klaim `exp` JWT bergeser sejauh offset server."""
    return int(datetime.now(timezone.utc).timestamp())


def simpan_waktu(dt):
    return dt.strftime(FORMAT_WAKTU)


def baca_waktu(nilai):
    if not nilai:
        return None
    return datetime.strptime(str(nilai)[:19], FORMAT_WAKTU)


# ---------------------------------------------------------------- password

def hash_sandi(sandi):
    return generate_password_hash(sandi)


def cek_sandi(sandi, hash_tersimpan):
    if not hash_tersimpan:
        return False
    try:
        return check_password_hash(hash_tersimpan, sandi)
    except (ValueError, TypeError):
        return False


PESAN_USERNAME = "username 3-30 karakter: huruf, angka, titik, garis bawah, dasbor"


def validasi_username(username):
    """Validasi tipe dan format username; kembalikan versi tanpa spasi tepi."""
    if not isinstance(username, str):
        raise ValueError("username wajib teks")
    bersih = _rapikan(username)
    if not RE_USERNAME.fullmatch(bersih):
        raise ValueError(PESAN_USERNAME)
    return bersih


def validasi_akun(username, email, sandi):
    """Kembalikan daftar pesan error (kosong = valid)."""
    galat = []
    if not RE_USERNAME.match(username or ""):
        galat.append(PESAN_USERNAME)
    if not RE_EMAIL.match(email or ""):
        galat.append("format email tidak sah")
    if not sandi or len(sandi) < PANJANG_MIN_SANDI:
        galat.append(f"kata sandi minimal {PANJANG_MIN_SANDI} karakter")
    return galat


# ---------------------------------------------------------------- kode email
PURPOSE_DAFTAR = "daftar"
PURPOSE_LUPA_SANDI = "lupa_sandi"
PURPOSE_KODE = (PURPOSE_DAFTAR, PURPOSE_LUPA_SANDI)

KODE_OK = "ok"
KODE_SALAH = "salah"
KODE_KEDALUARSA = "kedaluarsa"
KODE_TERLALU_BANYAK = "terlalu_banyak"
KODE_TIDAK_ADA = "tidak_ada"


def _normal_email(email):
    return _rapikan(email).lower()


def _hash_kode(email, purpose, kode):
    """Simpan hanya HMAC kode. Kode 6 digit entropinya rendah, jadi pembatas
    percobaan (bukan kerumitan hash) yang menjaga endpoint ini."""
    pesan = f"{_normal_email(email)}:{purpose}:{kode}".encode()
    return hmac.new(rahasia_jwt().encode(), pesan, hashlib.sha256).hexdigest()


def buat_kode_email(con, email, purpose, request_ip=None):
    """Buat kode 6 digit baru, batalkan kode lama yang belum dipakai.
    Kode asli hanya dikembalikan ke pemanggil untuk dikirim lewat email."""
    if purpose not in PURPOSE_KODE:
        raise ValueError("purpose kode email tidak dikenal")
    email = _normal_email(email)
    kode = f"{secrets.randbelow(1_000_000):06d}"
    sekarang = simpan_waktu(waktu_now())
    con.execute(
        "UPDATE kode_email SET used_at=? WHERE email=? AND purpose=?"
        " AND used_at IS NULL", (sekarang, email, purpose))
    con.execute(
        "INSERT INTO kode_email (email, purpose, code_hash, expires_at, request_ip)"
        " VALUES (?,?,?,?,?)",
        (email, purpose, _hash_kode(email, purpose, kode),
         simpan_waktu(waktu_now() + timedelta(seconds=TTL_KODE_EMAIL_DETIK)),
         request_ip))
    con.commit()
    return kode


def cek_kode_email(con, email, purpose, kode):
    """Verifikasi kode sekali pakai. (status, sisa_percobaan)."""
    if purpose not in PURPOSE_KODE:
        return KODE_TIDAK_ADA, 0
    email = _normal_email(email)
    kode = (kode or "").strip()
    baris = con.execute(
        "SELECT * FROM kode_email WHERE email=? AND purpose=? AND used_at IS NULL"
        " ORDER BY id DESC LIMIT 1", (email, purpose)).fetchone()
    if baris is None:
        return KODE_TIDAK_ADA, 0
    if baca_waktu(baris["expires_at"]) <= waktu_now():
        con.execute("UPDATE kode_email SET used_at=? WHERE id=?",
                    (simpan_waktu(waktu_now()), baris["id"]))
        con.commit()
        return KODE_KEDALUARSA, 0
    percobaan = int(baris["attempts"]) + 1
    if not hmac.compare_digest(baris["code_hash"], _hash_kode(email, purpose, kode)):
        con.execute("UPDATE kode_email SET attempts=? WHERE id=?",
                    (percobaan, baris["id"]))
        con.commit()
        sisa = max(MAKS_PERCOBAAN_KODE - percobaan, 0)
        if sisa == 0:
            con.execute("UPDATE kode_email SET used_at=? WHERE id=?",
                        (simpan_waktu(waktu_now()), baris["id"]))
            con.commit()
            return KODE_TERLALU_BANYAK, 0
        return KODE_SALAH, sisa
    con.execute("UPDATE kode_email SET attempts=?, used_at=? WHERE id=?",
                (percobaan, simpan_waktu(waktu_now()), baris["id"]))
    con.commit()
    return KODE_OK, 0


# ---------------------------------------------------------------- access token (JWT HS256)

def _b64_enc(raw):
    return base64.urlsafe_b64encode(raw).rstrip(b"=")


def _b64_dec(teks):
    return base64.urlsafe_b64decode(teks + "=" * (-len(teks) % 4))


def rahasia_jwt(baris_secret=None):
    """Env dulu, lalu berkas persisten (harus sama antar-worker gunicorn)."""
    if baris_secret:
        return baris_secret
    dari_env = os.getenv("JWT_SECRET")
    if dari_env:
        return dari_env
    if os.path.exists(SECRET_FILE):
        with open(SECRET_FILE, encoding="utf-8") as f:
            isi = f.read().strip()
            if isi:
                return isi
    baru = secrets.token_hex(32)
    with open(SECRET_FILE, "w", encoding="utf-8") as f:
        f.write(baru)
    return baru


def buat_access_token(user, secret=None, ttl=None):
    """user: baris `users` (punya id/username/role) -> (token, kedaluarsa_epoch)."""
    secret = rahasia_jwt(secret)
    ttl = TTL_AKSES_DETIK if ttl is None else ttl
    sekarang = epoch_now()
    kedaluarsa = sekarang + ttl
    klaim = {
        "sub": str(user["id"]),
        "role": user["role"],
        "nama": user["username"],
        "iat": sekarang,
        "exp": kedaluarsa,
    }
    header = _b64_enc(json.dumps({"alg": "HS256", "typ": "JWT"},
                                 separators=(",", ":")).encode())
    body = _b64_enc(json.dumps(klaim, separators=(",", ":")).encode())
    pesan = header + b"." + body
    tanda = _b64_enc(hmac.new(secret.encode(), pesan, hashlib.sha256).digest())
    return (pesan + b"." + tanda).decode(), kedaluarsa


def baca_access_token(token, secret=None):
    """Kembalikan klaim dict, atau None bila tanda tangan/sudah kedaluarsa."""
    if not token:
        return None
    secret = rahasia_jwt(secret)
    try:
        header, body, tanda = token.split(".")
        isi_tanda = _b64_dec(tanda)
    except (ValueError, TypeError):
        return None
    pesan = (header + "." + body).encode()
    harapan = hmac.new(secret.encode(), pesan, hashlib.sha256).digest()
    if not hmac.compare_digest(isi_tanda, harapan):
        return None
    try:
        klaim = json.loads(_b64_dec(body))
    except (ValueError, TypeError, UnicodeDecodeError):
        return None
    if int(klaim.get("exp", 0)) <= epoch_now():
        return None
    return klaim


# ---------------------------------------------------------------- refresh token

def buat_refresh_token():
    raw = secrets.token_urlsafe(32)  # 256 bit
    return raw, hashlib.sha256(raw.encode()).hexdigest()


def simpan_sesi(con, user_id, family_id=None, user_agent=None, ip_hint=None,
                user_agent_terakhir=None, ip_terakhir=None):
    """Catat refresh token baru; kembalikan (raw, family_id).

    `user_agent`/`ip_hint` = sinyal pertama family (diwarisi saat rotasi);
    `*_terakhir` = sinyal percobaan terbaru, supaya perubahan perangkat bisa dilaporkan.
    """
    raw, hash_token = buat_refresh_token()
    family = family_id or secrets.token_hex(16)
    kedaluarsa = simpan_waktu(waktu_now() + timedelta(seconds=TTL_REFRESH_DETIK))
    con.execute(
        "INSERT INTO refresh_tokens (user_id, token_hash, family_id, user_agent,"
        " ip_hint, user_agent_terakhir, ip_terakhir, expires_at)"
        " VALUES (?,?,?,?,?,?,?,?)",
        (user_id, hash_token, family, user_agent, ip_hint,
         user_agent_terakhir if user_agent_terakhir is not None else user_agent,
         ip_terakhir if ip_terakhir is not None else ip_hint, kedaluarsa))
    con.commit()
    return raw, family


def cabut_sesi(con, family_id=None, user_id=None):
    if family_id:
        con.execute("UPDATE refresh_tokens SET revoked_at=? "
                    "WHERE family_id=? AND revoked_at IS NULL",
                    (simpan_waktu(waktu_now()), family_id))
    if user_id is not None:
        con.execute("UPDATE refresh_tokens SET revoked_at=? "
                    "WHERE user_id=? AND revoked_at IS NULL",
                    (simpan_waktu(waktu_now()), user_id))
    con.commit()


def cabut_kedaluarsa(con, older_than_days=1):
    """Bersihkan baris token yang sudah lewat umur (pemeliharaan, bukan keamanan)."""
    batas = simpan_waktu(waktu_now() - timedelta(days=older_than_days))
    cur = con.execute("DELETE FROM refresh_tokens WHERE expires_at < ?", (batas,))
    con.commit()
    return cur.rowcount


STATUS_OK = "ok"
STATUS_TIDAK_SAH = "tidak_sah"
STATUS_DAUR_ULANG = "kedaluarsa"
STATUS_PENGGUNAAN_ULTANG = "pemakaian_ulang"
STATUS_NONAKTIF = "nonaktif"
STATUS_BELUM_VERIFIKASI = "belum_verifikasi"


def _paket_akses(user, access, kedaluarsa_epoch):
    """Payload sesi tanpa refresh token (dipakai _paket & ubah_username)."""
    return {
        "user": _profil(user),
        "token_type": "Bearer",
        "access_token": access,
        "expires_in": max(kedaluarsa_epoch - epoch_now(), 0),
        "access_kedaluarsa": simpan_waktu(
            datetime.fromtimestamp(kedaluarsa_epoch, timezone.utc).replace(tzinfo=None)),
    }


def _paket(user, access, raw_refresh, family, kedaluarsa_epoch):
    """Badan respons /auth/login|register|refresh. `expires_in` = detik sisa (RFC 6749)."""
    return {
        **_paket_akses(user, access, kedaluarsa_epoch),
        "refresh_token": raw_refresh,
        "family_id": family,
    }


def tukar_refresh_token(con, raw_token, user_agent=None, ip_hint=None):
    """Rotasi refresh token.

    Kembalikan (status, data). data = dict(user, access, refresh, family) saat ok.
    Token lama ditandai revoked_at; bila token yang sudah revoked dipakai lagi,
    seluruh family dicabut -> STATUS_PENGGUNAAN_ULTANG.
    """
    if not raw_token:
        return STATUS_TIDAK_SAH, None
    hash_token = hashlib.sha256(raw_token.encode()).hexdigest()
    baris = con.execute("SELECT * FROM refresh_tokens WHERE token_hash=?",
                        (hash_token,)).fetchone()
    if baris is None:
        return STATUS_TIDAK_SAH, None
    if baris["revoked_at"] is not None:
        cabut_sesi(con, family_id=baris["family_id"])
        return STATUS_PENGGUNAAN_ULTANG, None
    if baca_waktu(baris["expires_at"]) <= waktu_now():
        return STATUS_DAUR_ULANG, None
    user = con.execute("SELECT * FROM users WHERE id=?", (baris["user_id"],)).fetchone()
    if user is None or not user["is_active"]:
        cabut_sesi(con, family_id=baris["family_id"])
        return STATUS_NONAKTIF, None
    con.execute("UPDATE refresh_tokens SET revoked_at=? WHERE id=?",
                (simpan_waktu(waktu_now()), baris["id"]))
    # Sinyal "pertama" diwarisi lintas rotasi; sinyal terbaru dicatat terpisah
    # supaya sesi yang pindah perangkat/jaringan bisa dilaporkan (sinyal lunak).
    awal_ua = baris["user_agent"] or user_agent
    awal_ip = baris["ip_hint"] or ip_hint
    raw_baru, family = simpan_sesi(con, user["id"], baris["family_id"],
                                   awal_ua, awal_ip,
                                   user_agent_terakhir=user_agent,
                                   ip_terakhir=ip_hint)
    access, kedaluarsa = buat_access_token(user)
    return STATUS_OK, _paket(user, access, raw_baru, family, kedaluarsa)


def kedaluarsa_refresh(con, raw_token):
    """Revoke milik token ini saja (logout). True bila ada barisnya."""
    hash_token = hashlib.sha256((raw_token or "").encode()).hexdigest()
    cur = con.execute("UPDATE refresh_tokens SET revoked_at=? WHERE token_hash=?"
                      " AND revoked_at IS NULL", (simpan_waktu(waktu_now()), hash_token))
    con.commit()
    return cur.rowcount > 0


# ---------------------------------------------------------------- pembatas percobaan

def batas_percobaan(con, kunci, maks, jendela_detik):
    """Fixed-window counter di DB, bukan memori proses: VPS menjalankan 2 worker
    gunicorn, jadi limiter in-memory hanya membagi dua batas. (diizinkan, tunggu)."""
    sekarang = epoch_now()
    baris = con.execute("SELECT mulai, jumlah FROM percobaan_auth WHERE kunci=?",
                        (kunci,)).fetchone()
    if baris is None or sekarang - int(baris["mulai"]) >= jendela_detik:
        con.execute(
            "INSERT INTO percobaan_auth (kunci, mulai, jumlah) VALUES (?,?,1)"
            " ON CONFLICT(kunci) DO UPDATE SET mulai=excluded.mulai, jumlah=1",
            (kunci, sekarang))
        con.commit()
        return True, 0
    if int(baris["jumlah"]) >= maks:
        return False, max(int(baris["mulai"]) + jendela_detik - sekarang, 1)
    con.execute("UPDATE percobaan_auth SET jumlah=jumlah+1 WHERE kunci=?", (kunci,))
    con.commit()
    return True, 0


def hapus_percobaan(con, kunci):
    con.execute("DELETE FROM percobaan_auth WHERE kunci=?", (kunci,))
    con.commit()


def bersihkan_percobaan(con, umur_detik=86400):
    cur = con.execute("DELETE FROM percobaan_auth WHERE mulai < ?",
                      (epoch_now() - umur_detik,))
    con.commit()
    return cur.rowcount


def bersihkan_kode_email(con, umur_detik=2 * 86400):
    """Buang kode email yang sudah lama (kedaluarsa 10 menit, bukan arsip)."""
    batas = simpan_waktu(waktu_now() - timedelta(seconds=umur_detik))
    cur = con.execute("DELETE FROM kode_email WHERE created_at < ?", (batas,))
    con.commit()
    return cur.rowcount


# ---------------------------------------------------------------- sesi per perangkat

def daftar_sesi(con, user_id):
    """Sesi aktif user (satu baris per family yang masih hidup), terbaru dulu."""
    return con.execute(
        "SELECT id, family_id, user_agent, ip_hint, user_agent_terakhir,"
        " ip_terakhir, created_at, expires_at FROM refresh_tokens"
        " WHERE user_id=? AND revoked_at IS NULL AND expires_at > ?"
        " ORDER BY created_at DESC, id DESC",
        (user_id, simpan_waktu(waktu_now()))).fetchall()


def cabut_sesi_id(con, user_id, sesi_id):
    cur = con.execute("UPDATE refresh_tokens SET revoked_at=? WHERE id=?"
                      " AND user_id=? AND revoked_at IS NULL",
                      (simpan_waktu(waktu_now()), sesi_id, user_id))
    con.commit()
    return cur.rowcount > 0


def cabut_sesi_lain(con, user_id, family_id=None):
    """Cabut sesi user selain `family_id`; tanpa family_id = semua sesi."""
    sql = ("UPDATE refresh_tokens SET revoked_at=? WHERE user_id=?"
           " AND revoked_at IS NULL")
    params = [simpan_waktu(waktu_now()), user_id]
    if family_id:
        sql += " AND family_id<>?"
        params.append(family_id)
    cur = con.execute(sql, params)
    con.commit()
    return cur.rowcount


def sesi_aktif_user(con, user_id):
    return con.execute(
        "SELECT COUNT(*) c FROM refresh_tokens WHERE user_id=? AND revoked_at IS NULL"
        " AND expires_at > ?", (user_id, simpan_waktu(waktu_now()))).fetchone()["c"]


def sandi_benar(con, user_id, sandi):
    user = ambil_user(con, user_id=user_id)
    return user is not None and cek_sandi(sandi, user["password_hash"])


# ---------------------------------------------------------------- akun

def _profil(user):
    return {
        "id": user["id"],
        "username": user["username"],
        "email": user["email"],
        "role": user["role"],
        "is_active": bool(user["is_active"]),
        "email_verified": bool(user["email_verified_at"]),
        "created_at": user["created_at"],
    }


def _rapikan(teks):
    """Buang spasi berlebih. Huruf besar-kecil tidak diurus di sini: kolom email dan
    username COLLATE NOCASE, jadi perbandingan sudah tidak peka kasus di SQLite."""
    return (teks or "").strip()


def buat_user(con, username, email, sandi, role="user", email_verified=True):
    """Insert akun baru. Raise ValueError bila tidak valid atau sudah terdaftar.

    `email_verified=False` dipakai pendaftaran mobile: akun belum boleh login
    sampai kode email dikonfirmasi. Akun lama/admin tetap terverifikasi.
    """
    username, email = _rapikan(username), _rapikan(email).lower()
    galat = validasi_akun(username, email, sandi)
    if galat:
        raise ValueError("; ".join(galat))
    if role not in ("user", "admin"):
        raise ValueError("role harus 'user' atau 'admin'")
    ada = con.execute("SELECT id FROM users WHERE email=? OR username=?",
                      (email, username)).fetchone()
    if ada:
        raise ValueError("email atau username sudah terdaftar")
    terverifikasi = simpan_waktu(waktu_now()) if email_verified else None
    con.execute(
        "INSERT INTO users (username, email, password_hash, role, email_verified_at)"
        " VALUES (?,?,?,?,?)",
        (username, email, hash_sandi(sandi), role, terverifikasi))
    con.commit()
    return _profil(ambil_user(con, email=email))


def ambil_user(con, email=None, username=None, user_id=None):
    if email:
        return con.execute("SELECT * FROM users WHERE email=?", (_rapikan(email),)).fetchone()
    if username:
        return con.execute("SELECT * FROM users WHERE username=?",
                           (_rapikan(username),)).fetchone()
    if user_id is not None:
        return con.execute("SELECT * FROM users WHERE id=?", (user_id,)).fetchone()
    raise ValueError("butuh email, username, atau user_id")


def verifikasi(con, email, sandi):
    """Cek kredensial TANPA membuka sesi - dipakai panel web yang pakai cookie.
    (status, baris users | None)."""
    user = ambil_user(con, email=email) if email else None
    if user is None:
        hash_sandi(sandi or "")  # samakan waktu respons untuk email tak dikenal
        return STATUS_TIDAK_SAH, None
    if not cek_sandi(sandi, user["password_hash"]):
        return STATUS_TIDAK_SAH, None
    if not user["is_active"]:
        return STATUS_NONAKTIF, None
    if not user["email_verified_at"]:
        return STATUS_BELUM_VERIFIKASI, user
    return STATUS_OK, user


def buka_sesi(con, user, user_agent=None, ip_hint=None):
    """Catat login + terbitkan pasangan token untuk user yang sudah lolos verifikasi."""
    con.execute("UPDATE users SET last_login_at=? WHERE id=?",
                (simpan_waktu(waktu_now()), user["id"]))
    con.commit()
    raw, family = simpan_sesi(con, user["id"], None, user_agent, ip_hint)
    access, kedaluarsa = buat_access_token(user)
    return _paket(user, access, raw, family, kedaluarsa)


def masuk(con, email, sandi, user_agent=None, ip_hint=None):
    """Autentikasi + buka sesi. (status, data); data sama dengan tukar_refresh_token."""
    status, user = verifikasi(con, email, sandi)
    if status != STATUS_OK:
        return status, None
    return STATUS_OK, buka_sesi(con, user, user_agent, ip_hint)


def ganti_sandi(con, email, sandi_baru):
    if not sandi_baru or len(sandi_baru) < PANJANG_MIN_SANDI:
        raise ValueError(f"kata sandi minimal {PANJANG_MIN_SANDI} karakter")
    user = ambil_user(con, email=email)
    if user is None:
        raise ValueError("akun tidak ditemukan")
    con.execute("UPDATE users SET password_hash=? WHERE id=?",
                (hash_sandi(sandi_baru), user["id"]))
    cabut_sesi(con, user_id=user["id"])  # ganti sandi = semua sesi perangkat mati
    return user["id"]


def ubah_username(con, user_id, username_baru):
    """Ubah username akun aktif dan terbitkan access token baru tanpa mencabut sesi."""
    username = validasi_username(username_baru)
    user = con.execute("SELECT * FROM users WHERE id=?", (user_id,)).fetchone()
    if user is None or not user["is_active"]:
        raise LookupError("akun nonaktif atau tidak ada")
    bentrok = con.execute(
        "SELECT id FROM users WHERE username=? AND id<>?",
        (username, user["id"]),
    ).fetchone()
    if bentrok is not None:
        raise sqlite3.IntegrityError("username sudah terdaftar")
    try:
        con.execute("UPDATE users SET username=? WHERE id=?", (username, user["id"]))
        con.commit()
    except sqlite3.IntegrityError as exc:
        con.rollback()
        raise sqlite3.IntegrityError("username sudah terdaftar") from exc
    user_baru = ambil_user(con, user_id=user["id"])
    access, kedaluarsa = buat_access_token(user_baru)
    return _paket_akses(user_baru, access, kedaluarsa)


def tandai_email_terverifikasi(con, user_id):
    """Aktifkan akun setelah kode email benar; idempoten."""
    con.execute(
        "UPDATE users SET email_verified_at=COALESCE(email_verified_at, ?)"
        " WHERE id=?", (simpan_waktu(waktu_now()), user_id))
    con.commit()
    return ambil_user(con, user_id=user_id)


def cari_user_google(con, google_sub):
    return con.execute("SELECT * FROM users WHERE google_sub=?",
                       (google_sub,)).fetchone()


def tautkan_google(con, user_id, google_sub):
    con.execute("UPDATE users SET google_sub=? WHERE id=?", (google_sub, user_id))
    con.commit()
    return ambil_user(con, user_id=user_id)


def _username_google(con, nama, email):
    """Username 3-30 karakter yang unik, diturunkan dari nama/email Google."""
    dasar = re.sub(r"[^A-Za-z0-9._-]", "", (nama or "").strip())
    if len(dasar) < 3:
        dasar = re.sub(r"[^A-Za-z0-9._-]", "", (email or "").split("@")[0])
    dasar = (dasar or "pengguna")[:24]
    if len(dasar) < 3:
        dasar = "pengguna"
    calon = dasar
    urutan = 2
    while con.execute("SELECT 1 FROM users WHERE username=?", (calon,)).fetchone():
        akhiran = f"-{urutan}"
        calon = f"{dasar[:30 - len(akhiran)]}{akhiran}"
        urutan += 1
    return calon


def buat_user_google(con, google_sub, email, nama):
    """Buat akun Google-only. Sandi acak tidak pernah diberitahukan; pengguna
    dapat memakai lupa sandi bila ingin menambahkan sandi."""
    username = _username_google(con, nama, email)
    sandi_acak = secrets.token_urlsafe(32)
    user = buat_user(con, username, email, sandi_acak, email_verified=True)
    con.execute("UPDATE users SET google_sub=? WHERE id=?", (google_sub, user["id"]))
    con.commit()
    return ambil_user(con, user_id=user["id"])


def pastikan_admin(con, email=None, username=None, sandi=None):
    """Bootstrak akun admin dari env ADMIN_EMAIL/ADMIN_USERNAME/ADMIN_PASSWORD.

    Tidak menimpa admin yang sudah ada (hanya membuat bila belum ada), supaya
    reseed/`migrate.py` berulang tidak pernah mereset sandi admin.
    """
    email = (email or os.getenv("ADMIN_EMAIL", "admin@rumahpoint.local")).strip().lower()
    username = username or os.getenv("ADMIN_USERNAME", "admin")
    sandi = sandi or os.getenv("ADMIN_PASSWORD", "rumahpoint-admin")
    ada = ambil_user(con, email=email)
    if ada:
        if ada["role"] != "admin":
            con.execute("UPDATE users SET role='admin' WHERE id=?", (ada["id"],))
            con.commit()
            return "dinaikkan", ada["id"]
        return "sudah ada", ada["id"]
    user = buat_user(con, username, email, sandi, role="admin")
    return "dibuat", user["id"]


ADMIN_BAWAAN = "rumahpoint-admin"


# ---------------------------------------------------------------- CLI

def main():
    ap = argparse.ArgumentParser(description="Kelola akun & sesi Rumah Point")
    ap.add_argument("--db", default=os.getenv("RP_DB", DEFAULT_DB))
    sub = ap.add_subparsers(dest="perintah", required=True)
    sub.add_parser("daftar", help="tampilkan semua akun")
    sub.add_parser("bootstrap-admin", help="buat akun admin dari env ADMIN_*")
    sub.add_parser("bersihkan-token", help="hapus refresh token kedaluarsa")
    p_sandi = sub.add_parser("ganti-sandi", help="ganti sandi + cabut sesi akun")
    p_sandi.add_argument("email")
    p_sandi.add_argument("--sandi", help="tanpa opsi ini: minta input tersembunyi")
    p_non = sub.add_parser("nonaktifkan", help="is_active=0 + cabut sesi")
    p_non.add_argument("email")
    args = ap.parse_args()

    con = koneksi(args.db)
    if args.perintah == "daftar":
        rows = con.execute(
            "SELECT u.*, COUNT(r.id) sesi_aktif FROM users u"
            " LEFT JOIN refresh_tokens r ON r.user_id=u.id AND r.revoked_at IS NULL"
            " AND r.expires_at > ? GROUP BY u.id ORDER BY u.id",
            (simpan_waktu(waktu_now()),)).fetchall()
        if not rows:
            print("[auth] belum ada akun. Jalankan: python database/auth.py bootstrap-admin")
        for r in rows:
            print(f"  #{r['id']:<3} {r['email']:<32} {r['role']:<5}"
                  f" aktif={'ya' if r['is_active'] else 'TIDAK'}"
                  f" sesi={r['sesi_aktif']} masuk={r['last_login_at'] or '-'}")
    elif args.perintah == "bootstrap-admin":
        status, user_id = pastikan_admin(con)
        print(f"[auth] admin {status} (id={user_id}, db={args.db})")
        if os.getenv("ADMIN_PASSWORD", ADMIN_BAWAAN) == ADMIN_BAWAAN:
            print("[auth] PERINGATAN: memakai sandi dev bawaan 'rumahpoint-admin'."
                  " Set env ADMIN_PASSWORD di server.")
    elif args.perintah == "bersihkan-token":
        n_token = cabut_kedaluarsa(con)
        n_percobaan = bersihkan_percobaan(con)
        n_kode = bersihkan_kode_email(con)
        print(f"[auth] {n_token} baris refresh_tokens, {n_percobaan} baris"
              f" percobaan_auth, {n_kode} baris kode_email dihapus")
    elif args.perintah == "ganti-sandi":
        sandi = args.sandi or _minta_sandi()
        ganti_sandi(con, args.email, sandi)
        print(f"[auth] sandi {args.email} diganti; semua sesi perangkat dicabut")
    elif args.perintah == "nonaktifkan":
        user = ambil_user(con, email=args.email)
        if user is None:
            print(f"[auth] akun {args.email} tidak ada")
            sys.exit(1)
        con.execute("UPDATE users SET is_active=0 WHERE id=?", (user["id"],))
        con.commit()
        cabut_sesi(con, user_id=user["id"])
        print(f"[auth] {args.email} dinonaktifkan + sesi dicabut")
    con.close()


def _minta_sandi():
    import getpass

    pertama = getpass.getpass("Kata sandi baru: ")
    if pertama != getpass.getpass("Ulangi: "):
        sys.exit("kedua input berbeda")
    return pertama


if __name__ == "__main__":
    main()

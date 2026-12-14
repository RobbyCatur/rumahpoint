"""
Rumah Point - Migrasi Skema Database (idempotent, berbasis versi).
Setiap file database/migrations/NNN_nama.sql diterapkan berurutan, dicatat di
tabel schema_version, dan tidak pernah diterapkan dua kali.

Jalankan:  python database/migrate.py [--db PATH] [--verify]
Env:       RP_DB untuk override path DB (dipakai seed.py & uji).
"""
import argparse
import glob
import os
import sqlite3
import sys

BASE = os.path.dirname(os.path.abspath(__file__))
MIGRATIONS = os.path.join(BASE, "migrations")
DEFAULT_DB = os.path.join(BASE, "properti.db")

VERSION_TABLE_SQL = """
CREATE TABLE IF NOT EXISTS schema_version (
    versi INTEGER PRIMARY KEY,
    nama TEXT NOT NULL,
    diterapkan_pada TEXT NOT NULL DEFAULT (datetime('now'))
);
"""


def connect(path):
    con = sqlite3.connect(path)
    con.row_factory = sqlite3.Row
    con.execute("PRAGMA foreign_keys=ON")
    return con


def applied_versions(con):
    con.executescript(VERSION_TABLE_SQL)
    return {r["versi"] for r in con.execute("SELECT versi FROM schema_version")}


def split_statements(sql):
    out, buf = [], []
    for line in sql.splitlines():
        stripped = line.strip()
        if stripped.startswith("--") or not stripped:
            continue
        buf.append(line)
        if stripped.endswith(";"):
            out.append("\n".join(buf))
            buf = []
    if buf:
        out.append("\n".join(buf))
    return out


def apply(db_path, verbose=True):
    con = connect(db_path)
    done = applied_versions(con)
    changed = []
    for path in sorted(glob.glob(os.path.join(MIGRATIONS, "*.sql"))):
        fname = os.path.basename(path)
        versi = int(fname.split("_", 1)[0])
        if versi in done:
            continue
        sql = open(path, encoding="utf-8").read()
        for stmt in split_statements(sql):
            try:
                con.execute(stmt)
            except sqlite3.OperationalError as e:
                # resume aman: ALTER yang kolomnya sudah ada bukan kegagalan
                if "duplicate column name" not in str(e):
                    raise
        con.execute("INSERT OR IGNORE INTO schema_version (versi, nama) VALUES (?,?)",
                    (versi, fname))
        con.commit()
        changed.append(fname)
        if verbose:
            print(f"[migrate] diterapkan: {fname}")
    con.execute("PRAGMA journal_mode=WAL")
    con.commit()
    con.close()
    if verbose and not changed:
        print("[migrate] tidak ada migrasi baru; skema sudah terkini.")
    return changed


def _ada_tabel(con, nama):
    return con.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
                       (nama,)).fetchone() is not None


def checkpoint(db_path):
    """Kembalikan isi WAL ke berkas .db.

    `properti.db` ikut di-commit sebagai satu berkas sedangkan `-wal` di gitignore,
    jadi sesudah migrasi DB di disk tidak boleh bergantung pada berkas WAL.
    """
    con = connect(db_path)
    con.execute("PRAGMA wal_checkpoint(TRUNCATE)")
    con.close()


def verifikasi_auth(con, errors):
    """Gerbang migrasi 008-012: tabel ada, sandi hashed, tidak ada baris yatim."""
    kurang = [t for t in ("users", "refresh_tokens", "history", "percobaan_auth",
                          "kode_email")
              if not _ada_tabel(con, t)]
    if kurang:
        for t in kurang:
            errors.append(f"tabel {t} belum ada (migrasi 008-012 belum diterapkan)")
        return
    kolom = {r["name"] for r in con.execute("PRAGMA table_info(refresh_tokens)")}
    for k in ("user_agent_terakhir", "ip_terakhir"):
        if k not in kolom:
            errors.append(f"kolom refresh_tokens.{k} belum ada (migrasi 011)")
    kolom_users = {r["name"] for r in con.execute("PRAGMA table_info(users)")}
    for k in ("email_verified_at", "google_sub"):
        if k not in kolom_users:
            errors.append(f"kolom users.{k} belum ada (migrasi 012)")
    kolom_history = {r["name"] for r in con.execute("PRAGMA table_info(history)")}
    for k in ("sumber", "budget"):
        if k not in kolom_history:
            errors.append(f"kolom history.{k} belum ada (migrasi 014)")
    belum = con.execute(
        "SELECT COUNT(*) c FROM users WHERE email_verified_at IS NULL").fetchone()["c"]
    if belum:
        print(f"[verify] auth: {belum} akun belum terverifikasi (pendaftaran tertunda)")
    akun = con.execute("SELECT COUNT(*) c FROM users").fetchone()["c"]
    admin = con.execute("SELECT COUNT(*) c FROM users WHERE role='admin'"
                        " AND is_active=1").fetchone()["c"]
    sesi = con.execute("SELECT COUNT(*) c FROM refresh_tokens WHERE revoked_at IS NULL"
                       " AND expires_at > datetime('now')").fetchone()["c"]
    riwayat = con.execute("SELECT COUNT(*) c FROM history").fetchone()["c"]
    riwayat_budget = con.execute(
        "SELECT COUNT(*) c FROM history WHERE sumber='budget'").fetchone()["c"]
    print(f"[verify] auth: akun={akun} admin_aktif={admin} sesi_aktif={sesi}"
          f" riwayat={riwayat} (budget={riwayat_budget})")
    if admin == 0:
        errors.append("tidak ada akun admin aktif -> jalankan:"
                      " python database/auth.py bootstrap-admin")
    polos = con.execute(
        "SELECT COUNT(*) c FROM users WHERE password_hash NOT LIKE 'scrypt:%'"
        " AND password_hash NOT LIKE 'pbkdf2:%'").fetchone()["c"]
    if polos:
        errors.append(f"{polos} akun bukan memakai hash werkzeug (cek seed manual?)")
    yatim = con.execute(
        "SELECT COUNT(*) c FROM refresh_tokens r LEFT JOIN users u ON u.id=r.user_id"
        " WHERE u.id IS NULL").fetchone()["c"]
    if yatim:
        errors.append(f"{yatim} refresh_tokens menunjuk user yang tidak ada")
    yatim = con.execute(
        "SELECT COUNT(*) c FROM history h LEFT JOIN users u ON u.id=h.user_id"
        " WHERE u.id IS NULL").fetchone()["c"]
    if yatim:
        errors.append(f"{yatim} history menunjuk user yang tidak ada")
    ganda = con.execute(
        "SELECT COUNT(*) c FROM (SELECT family_id FROM refresh_tokens"
        " WHERE revoked_at IS NULL AND expires_at > datetime('now')"
        " GROUP BY family_id HAVING COUNT(*) > 1)").fetchone()["c"]
    if ganda:
        errors.append(f"{ganda} family punya lebih dari satu token aktif (rotasi bocor)")


def verify(db_path):
    """Gerbang verifikasi: 002 (kota), 008-012 (auth), FK, dan integritas berkas."""
    con = connect(db_path)
    errors = []
    try:
        n_null = con.execute(
            "SELECT COUNT(*) c FROM properti WHERE city_id IS NULL").fetchone()["c"]
        if n_null:
            errors.append(f"{n_null} baris properti punya city_id NULL")
        bad = con.execute(
            "SELECT COUNT(*) c FROM properti p JOIN cities c ON c.id=p.city_id "
            "WHERE c.status <> 'aktif'").fetchone()["c"]
        if bad:
            errors.append(f"{bad} baris: city_id menunjuk kota berstatus alias/nonaktif")
        fk = con.execute("PRAGMA foreign_key_check").fetchall()
        if fk:
            errors.append(f"foreign_key_check: {len(fk)} pelanggaran")
        rusak = con.execute("PRAGMA integrity_check").fetchone()[0]
        if rusak != "ok":
            errors.append(f"integrity_check: {rusak}")
        per_city = con.execute(
            "SELECT c.nama, COUNT(*) n FROM properti p JOIN cities c ON c.id=p.city_id "
            "GROUP BY c.nama ORDER BY n DESC LIMIT 15").fetchall()
        print("[verify] sebaran per kota:")
        for r in per_city:
            print(f"    {r['nama']:18s} {r['n']:4d}")
        verifikasi_auth(con, errors)
    except sqlite3.OperationalError as e:
        errors.append(f"skema belum lengkap: {e}")
    con.close()
    if errors:
        for e in errors:
            print(f"[verify] GAGAL: {e}")
        return False
    print("[verify] OK: semua gerbang lolos.")
    return True


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--db", default=os.getenv("RP_DB", DEFAULT_DB))
    ap.add_argument("--verify", action="store_true",
                    help="jalankan gerbang verifikasi tanpa menerapkan migrasi")
    args = ap.parse_args()
    if args.verify:
        sys.exit(0 if verify(args.db) else 1)
    apply(args.db)
    checkpoint(args.db)
    if not verify(args.db):
        sys.exit(1)


if __name__ == "__main__":
    main()

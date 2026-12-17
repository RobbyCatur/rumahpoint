"""Uji skema auth (migrasi 008-012) + helper database/auth.py.

Jalankan: pytest database/test_auth.py -q
DB dibuat sementara (tmp_path), properti.db sungguhan tidak disentuh.
"""
import os
import sqlite3
from datetime import timedelta

import pytest

import auth
from migrate import apply as apply_migrations


@pytest.fixture
def con(tmp_path, monkeypatch):
    db = tmp_path / "uji.db"
    monkeypatch.setenv("JWT_SECRET", "rahasia-uji")
    apply_migrations(str(db), verbose=False)
    con = auth.koneksi(str(db))
    con.execute("INSERT OR IGNORE INTO cities (nama, slug, provinsi)"
                " VALUES ('Kota Uji','kota-uji','Uji')")
    con.commit()
    yield con
    con.close()


def nama_tabel(con):
    rows = con.execute("SELECT name FROM sqlite_master WHERE type='table'").fetchall()
    return {r["name"] for r in rows}


# ------------------------------------------------------------------ skema

def test_migrasi_menambah_tabel_auth(con):
    assert {"users", "refresh_tokens", "history"} <= nama_tabel(con)


def test_migrasi_idempoten(con, tmp_path):
    db = str(tmp_path / "uji.db")
    apply_migrations(db, verbose=False)  # dijalankan dua kali tidak boleh gagal
    buat = auth.buat_user(con, "dupa", "dupa@example.com", "sandi-kuat-8")
    apply_migrations(db, verbose=False)
    assert auth.ambil_user(con, user_id=buat["id"])["email"] == "dupa@example.com"


def test_email_case_insensitive_dan_username_unik(con):
    auth.buat_user(con, "Robby", "Robby@Example.com", "sandi-kuat-8")
    with pytest.raises(ValueError, match="sudah terdaftar"):
        auth.buat_user(con, "orang-lain", "robby@example.com", "sandi-kuat-8")
    with pytest.raises(ValueError, match="sudah terdaftar"):
        auth.buat_user(con, "robby", "lain@example.com", "sandi-kuat-8")


def test_role_hanya_user_atau_admin(con):
    auth.buat_user(con, "uat", "uat@example.com", "sandi-kuat-8")
    with pytest.raises(sqlite3.IntegrityError):
        con.execute("UPDATE users SET role='superuser' WHERE username='uat'")


def test_sandi_teks_polos_ditolak(con):
    auth.buat_user(con, "uat", "uat@example.com", "sandi-kuat-8")
    with pytest.raises(sqlite3.IntegrityError):
        con.execute("UPDATE users SET password_hash='x' WHERE username='uat'")


def test_is_active_hanya_nol_atau_satu(con):
    auth.buat_user(con, "uat", "uat@example.com", "sandi-kuat-8")
    with pytest.raises(sqlite3.IntegrityError):
        con.execute("UPDATE users SET is_active=7 WHERE username='uat'")


def test_user_tanpa_id_ditolak_foreign_key(con):
    with pytest.raises(sqlite3.IntegrityError):
        con.execute("INSERT INTO refresh_tokens (user_id, token_hash, family_id,"
                    " expires_at) VALUES (999,'h','f','2030-01-01 00:00:00')")


def test_hapus_user_menghapus_token_dan_riwayat(con):
    user = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    auth.simpan_sesi(con, user["id"])
    con.execute("INSERT INTO history (user_id, lokasi, city_id, luas_m2, estimasi_harga)"
                " SELECT ?, 'Surabaya', id, 120, 350000000 FROM cities WHERE slug='kota-uji'",
                (user["id"],))
    con.commit()
    con.execute("DELETE FROM users WHERE id=?", (user["id"],))
    con.commit()
    assert con.execute("SELECT COUNT(*) c FROM refresh_tokens").fetchone()["c"] == 0
    assert con.execute("SELECT COUNT(*) c FROM history").fetchone()["c"] == 0


# ------------------------------------------------------------------ validasi kolom history

def test_history_menolak_angka_mustahil(con):
    user = auth.buat_user(con, "budi", "budi@example.com", "sandi-kuat-8")
    salah = [
        "INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga) VALUES (?,'X',0,1e8)",
        "INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga) VALUES (?,'X',100,0)",
        "INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga, confidence)"
        " VALUES (?,'X',100,1e8,1.5)",
        "INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga, kategori_harga)"
        " VALUES (?,'X',100,1e8,'Mahal Sekali')",
    ]
    for sql in salah:
        with pytest.raises(sqlite3.IntegrityError):
            con.execute(sql, (user["id"],))


def test_history_kategori_null_diperbolehkan(con):
    user = auth.buat_user(con, "sari", "sari@example.com", "sandi-kuat-8")
    con.execute("INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga)"
                " VALUES (?,'Kabupaten Siak',100,1e8)", (user["id"],))
    assert con.execute("SELECT kategori_harga FROM history").fetchone()["kategori_harga"] is None


# ------------------------------------------------------------------ login & token

def test_masuk_atau_tolak(con):
    auth.buat_user(con, "joko", "joko@example.com", "sandi-kuattt")
    status, data = auth.masuk(con, "joko@example.com", "sandi-kuattt")
    assert status == auth.STATUS_OK
    assert data["user"]["role"] == "user"
    assert auth.masuk(con, "joko@example.com", "salah")[0] == auth.STATUS_TIDAK_SAH
    assert auth.masuk(con, "tak@ada.com", "sandi-kuattt")[0] == auth.STATUS_TIDAK_SAH


def test_access_token_terverifikasi(con):
    auth.buat_user(con, "ani", "ani@example.com", "sandi-kuattt")
    _, data = auth.masuk(con, "ani@example.com", "sandi-kuattt")
    klaim = auth.baca_access_token(data["access_token"])
    assert klaim["role"] == "user" and klaim["sub"] == str(data["user"]["id"])
    rusak = data["access_token"][:-3] + "AAA"
    assert auth.baca_access_token(rusak) is None
    assert auth.baca_access_token(None) is None


def test_access_token_kedaluarsa(con, monkeypatch):
    auth.buat_user(con, "ida", "ida@example.com", "sandi-kuattt")
    token, _ = auth.buat_access_token(
        auth.ambil_user(con, email="ida@example.com"), ttl=-1)
    assert auth.baca_access_token(token) is None


def test_rotasi_refresh_token(con):
    auth.buat_user(con, "rizal", "rizal@example.com", "sandi-kuattt")
    _, lama = auth.masuk(con, "rizal@example.com", "sandi-kuattt")
    status, baru = auth.tukar_refresh_token(con, lama["refresh_token"])
    assert status == auth.STATUS_OK
    assert baru["refresh_token"] != lama["refresh_token"]
    assert baru["family_id"] == lama["family_id"]
    # token lama sudah revoked -> pemakaian ulang terdeteksi
    assert auth.tukar_refresh_token(con, lama["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG


def test_pemakaian_ulang_mencabut_satu_family(con):
    auth.buat_user(con, "dewi", "dewi@example.com", "sandi-kuattt")
    _, sesi = auth.masuk(con, "dewi@example.com", "sandi-kuattt")
    _, rotasi = auth.tukar_refresh_token(con, sesi["refresh_token"])
    # penyerang memakai token lama -> seluruh family mati, termasuk yang sah,
    # sehingga token hasil rotasi ikut berstatus revoked
    assert auth.tukar_refresh_token(con, sesi["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG
    assert auth.tukar_refresh_token(con, rotasi["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG
    aktif = con.execute("SELECT COUNT(*) c FROM refresh_tokens WHERE revoked_at IS NULL"
                        " AND family_id=?", (sesi["family_id"],)).fetchone()["c"]
    assert aktif == 0


def test_sesi_lain_tidak_ikut_dicabut(con):
    auth.buat_user(con, "fajar", "fajar@example.com", "sandi-kuattt")
    _, sesi_a = auth.masuk(con, "fajar@example.com", "sandi-kuattt")
    _, sesi_b = auth.masuk(con, "fajar@example.com", "sandi-kuattt")
    auth.tukar_refresh_token(con, sesi_a["refresh_token"])
    assert auth.tukar_refresh_token(con, sesi_a["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG
    assert auth.tukar_refresh_token(con, sesi_b["refresh_token"])[0] == auth.STATUS_OK


def test_refresh_kedaluarsa(con, tmp_path):
    user = auth.buat_user(con, "gina", "gina@example.com", "sandi-kuattt")
    raw, _ = auth.simpan_sesi(con, user["id"])
    lampau = auth.simpan_waktu(auth.waktu_now() - timedelta(days=1))
    con.execute("UPDATE refresh_tokens SET expires_at=?", (lampau,))
    con.commit()
    assert auth.tukar_refresh_token(con, raw)[0] == auth.STATUS_DAUR_ULANG


def test_user_nonaktif_diblokir(con):
    user = auth.buat_user(con, "hadi", "hadi@example.com", "sandi-kuattt")
    _, sesi = auth.masuk(con, "hadi@example.com", "sandi-kuattt")
    con.execute("UPDATE users SET is_active=0 WHERE id=?", (user["id"],))
    con.commit()
    assert auth.tukar_refresh_token(con, sesi["refresh_token"])[0] == auth.STATUS_NONAKTIF
    assert auth.masuk(con, "hadi@example.com", "sandi-kuattt")[0] == auth.STATUS_NONAKTIF


def test_logout_mencabut_satu_sesi_saja(con):
    auth.buat_user(con, "inti", "inti@example.com", "sandi-kuattt")
    _, a = auth.masuk(con, "inti@example.com", "sandi-kuattt")
    _, b = auth.masuk(con, "inti@example.com", "sandi-kuattt")
    assert auth.kedaluarsa_refresh(con, a["refresh_token"]) is True
    assert auth.tukar_refresh_token(con, a["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG
    assert auth.tukar_refresh_token(con, b["refresh_token"])[0] == auth.STATUS_OK


def test_ganti_sandi_mencabut_semua_sesi(con):
    auth.buat_user(con, "putri", "putri@example.com", "sandi-kuattt")
    _, sesi = auth.masuk(con, "putri@example.com", "sandi-kuattt")
    auth.ganti_sandi(con, "putri@example.com", "sandi-baru-123")
    assert auth.tukar_refresh_token(con, sesi["refresh_token"])[0] == auth.STATUS_PENGGUNAAN_ULTANG
    assert auth.masuk(con, "putri@example.com", "sandi-kuattt")[0] == auth.STATUS_TIDAK_SAH
    assert auth.masuk(con, "putri@example.com", "sandi-baru-123")[0] == auth.STATUS_OK


def test_sandi_terlalu_pendek_ditolak(con):
    with pytest.raises(ValueError, match="minimal"):
        auth.buat_user(con, "ok", "ok@example.com", "abc")
    with pytest.raises(ValueError, match="email"):
        auth.buat_user(con, "ok2", "bukan-email", "sandi-kuat-8")
    with pytest.raises(ValueError, match="username"):
        auth.buat_user(con, "x", "ok3@example.com", "sandi-kuat-8")


# ------------------------------------------------------------------ bootstrap admin

def test_bootstrap_admin_idempoten_dan_tidak_menimpa(con, monkeypatch):
    monkeypatch.setenv("ADMIN_EMAIL", "admin@uji.local")
    monkeypatch.setenv("ADMIN_PASSWORD", "sandi-admin-lama")
    status, _ = auth.pastikan_admin(con)
    assert status == "dibuat"
    admin = auth.ambil_user(con, email="admin@uji.local")
    assert admin["role"] == "admin"
    monkeypatch.setenv("ADMIN_PASSWORD", "sandi-admin-baru")
    assert auth.pastikan_admin(con)[0] == "sudah ada"
    # sandi lama tetap berlaku, sandi baru dari env diabaikan
    assert auth.masuk(con, "admin@uji.local", "sandi-admin-lama")[0] == auth.STATUS_OK


def test_naikkan_akun_user_menjadi_admin(con, monkeypatch):
    auth.buat_user(con, " operator ", "OPERATOR@uji.local", "sandi-kuat-8")
    monkeypatch.setenv("ADMIN_EMAIL", "operator@uji.local")
    status, _ = auth.pastikan_admin(con)
    assert status == "dinaikkan"
    assert auth.ambil_user(con, email="operator@uji.local")["role"] == "admin"


def test_email_disimpan_huruf_kecil(con):
    user = auth.buat_user(con, "citra", "Citra@Contoh.COM", "sandi-kuat-8")
    assert user["email"] == "citra@contoh.com"


def test_exp_jwt_berguna_epoch_utc_bukan_jam_lokal(con):
    """`exp` JWT harus epoch UTC sungguhan: token terbit 07.00 UTC berakhir 07.15 UTC.
    Kalau memakai naive datetime, angka ini bergeser sejauh offset (WIB = 7 jam)."""
    auth.buat_user(con, "jam", "jam@example.com", "sandi-kuattt")
    _, kedaluarsa = auth.buat_access_token(auth.ambil_user(con, email="jam@example.com"))
    assert abs((kedaluarsa - auth.epoch_now()) - auth.TTL_AKSES_DETIK) <= 2
    data = auth.masuk(con, "jam@example.com", "sandi-kuattt")[1]
    jarak = (auth.baca_waktu(data["access_kedaluarsa"]) - auth.waktu_now()).total_seconds()
    assert abs(jarak - auth.TTL_AKSES_DETIK) <= 2
    assert data["expires_in"] == pytest.approx(auth.TTL_AKSES_DETIK, abs=2)


def test_bersihkan_token_kedaluarsa(con):
    user = auth.buat_user(con, "tono", "tono@example.com", "sandi-kuattt")
    auth.simpan_sesi(con, user["id"])
    lampau = auth.simpan_waktu(auth.waktu_now() - timedelta(days=30))
    con.execute("UPDATE refresh_tokens SET expires_at=?", (lampau,))
    con.commit()
    assert auth.cabut_kedaluarsa(con) == 1


# ------------------------------------------------------------------ pembatas & sesi (011)

def test_batas_percobaan_fixed_window(con):
    kunci = "login:uji@contoh.com"
    assert auth.batas_percobaan(con, kunci, 3, 60) == (True, 0)
    assert auth.batas_percobaan(con, kunci, 3, 60)[0] is True
    assert auth.batas_percobaan(con, kunci, 3, 60)[0] is True
    diizinkan, tunggu = auth.batas_percobaan(con, kunci, 3, 60)
    assert diizinkan is False and 0 < tunggu <= 60
    auth.hapus_percobaan(con, kunci)
    assert auth.batas_percobaan(con, kunci, 3, 60)[0] is True


def test_batas_percobaan_jendela_berlalu(con):
    kunci = "login:jendela"
    auth.batas_percobaan(con, kunci, 1, 60)
    assert auth.batas_percobaan(con, kunci, 1, 60)[0] is False
    con.execute("UPDATE percobaan_auth SET mulai=mulai-120 WHERE kunci=?", (kunci,))
    con.commit()
    assert auth.batas_percobaan(con, kunci, 1, 60)[0] is True


def test_bersihkan_percobaan_lama(con):
    auth.batas_percobaan(con, "lama", 5, 60)
    con.execute("UPDATE percobaan_auth SET mulai=mulai-86400*2")
    con.commit()
    assert auth.bersihkan_percobaan(con) == 1


def test_bersihkan_kode_email_lama(con):
    auth.buat_kode_email(con, "kode@example.com", auth.PURPOSE_DAFTAR)
    assert auth.bersihkan_kode_email(con) == 0  # kode baru masih dipakai
    con.execute("UPDATE kode_email SET created_at=datetime('now','-3 days')")
    con.commit()
    assert auth.bersihkan_kode_email(con) == 1


def test_sesi_menyimpan_sinyal_pertama_dan_terakhir(con):
    user = auth.buat_user(con, "sinar", "sinar@example.com", "sandi-kuat-8")
    raw, family = auth.simpan_sesi(con, user["id"], None, "UA-awal", "1.1.1.1")
    status, data = auth.tukar_refresh_token(con, raw, "UA-baru", "2.2.2.2")
    assert status == auth.STATUS_OK and data["family_id"] == family
    sesi = auth.daftar_sesi(con, user["id"])
    assert len(sesi) == 1
    s = sesi[0]
    assert s["user_agent"] == "UA-awal" and s["ip_hint"] == "1.1.1.1"
    assert s["user_agent_terakhir"] == "UA-baru" and s["ip_terakhir"] == "2.2.2.2"


def test_cabut_sesi_id_dan_semua_lain(con):
    user = auth.buat_user(con, "cabut", "cabut@example.com", "sandi-kuat-8")
    raw_a, fam_a = auth.simpan_sesi(con, user["id"], None, "A", "1.1.1.1")
    raw_b, _ = auth.simpan_sesi(con, user["id"], None, "B", "2.2.2.2")
    sesi = auth.daftar_sesi(con, user["id"])
    id_a = next(r["id"] for r in sesi if r["family_id"] == fam_a)
    assert auth.cabut_sesi_id(con, user["id"], id_a) is True
    assert auth.cabut_sesi_id(con, user["id"], id_a) is False
    assert auth.tukar_refresh_token(con, raw_a)[0] == auth.STATUS_PENGGUNAAN_ULTANG
    assert auth.cabut_sesi_lain(con, user["id"]) >= 1
    assert auth.tukar_refresh_token(con, raw_b)[0] == auth.STATUS_PENGGUNAAN_ULTANG


def test_cabut_sesi_milik_orang_lain_ditolak(con):
    a = auth.buat_user(con, "pemilik", "pemilik@example.com", "sandi-kuat-8")
    b = auth.buat_user(con, "penyusup", "penyusup@example.com", "sandi-kuat-8")
    raw, _ = auth.simpan_sesi(con, a["id"])
    id_a = auth.daftar_sesi(con, a["id"])[0]["id"]
    assert auth.cabut_sesi_id(con, b["id"], id_a) is False
    assert auth.tukar_refresh_token(con, raw)[0] == auth.STATUS_OK


def test_sandi_benar(con):
    user = auth.buat_user(con, "cek", "cek@example.com", "sandi-kuat-8")
    assert auth.sandi_benar(con, user["id"], "sandi-kuat-8") is True
    assert auth.sandi_benar(con, user["id"], "salah") is False
    assert auth.sandi_benar(con, 999, "sandi-kuat-8") is False


# ------------------------------------------------------------------ reseed aman

def test_kosongkan_tabel_latih_tidak_menghapus_akun(con):
    """`seed.py` dimuat ulang di atas DB yang sama: akun & riwayat harus bertahan."""
    from seed import kosongkan_tabel_latih

    user = auth.buat_user(con, "zaki", "zaki@example.com", "sandi-kuat-8")
    auth.simpan_sesi(con, user["id"])
    con.execute("INSERT INTO history (user_id, lokasi, luas_m2, estimasi_harga)"
                " VALUES (?,'Surabaya',120,350000000)", (user["id"],))
    con.execute("INSERT INTO properti (lokasi, luas_m2, harga) VALUES ('Surabaya',120,3e8)")
    con.commit()
    kosongkan_tabel_latih(con)
    assert con.execute("SELECT COUNT(*) c FROM properti").fetchone()["c"] == 0
    assert auth.ambil_user(con, user_id=user["id"]) is not None
    assert con.execute("SELECT COUNT(*) c FROM history").fetchone()["c"] == 1
    assert con.execute("SELECT COUNT(*) c FROM refresh_tokens").fetchone()["c"] == 1


# ------------------------------------------------------------------ ubah username

def test_ubah_username_sukses_trim_dan_sinkron_jwt(con):
    user = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    hasil = auth.ubah_username(con, user["id"], "  ratna.baru_01  ")
    assert hasil["user"]["username"] == "ratna.baru_01"
    assert hasil["token_type"] == "Bearer"
    assert "refresh_token" not in hasil
    klaim = auth.baca_access_token(hasil["access_token"])
    assert klaim["nama"] == "ratna.baru_01"
    assert klaim["sub"] == str(user["id"])
    assert auth.ambil_user(con, user_id=user["id"])["username"] == "ratna.baru_01"


def test_ubah_username_kapitalisasi_sendiri(con):
    user = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    hasil = auth.ubah_username(con, user["id"], "Ratna")
    assert hasil["user"]["username"] == "Ratna"
    assert auth.baca_access_token(hasil["access_token"])["nama"] == "Ratna"
    assert auth.ambil_user(con, user_id=user["id"])["username"] == "Ratna"


def test_ubah_username_menolak_format_dan_non_string(con):
    user = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    for bukan_teks in (None, 123, True, ["ratna"]):
        with pytest.raises(ValueError, match="wajib teks"):
            auth.ubah_username(con, user["id"], bukan_teks)
    for format_salah in ("", "   ", "ab", "a" * 31, "ratna sari", "ratna!", "ratna@mail"):
        with pytest.raises(ValueError, match="3-30 karakter"):
            auth.ubah_username(con, user["id"], format_salah)
    assert auth.ambil_user(con, user_id=user["id"])["username"] == "ratna"


def test_ubah_username_menolak_bentrok_case_insensitive(con):
    auth.buat_user(con, "Robby", "robby@example.com", "sandi-kuat-8")
    ratna = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    for calon in ("robby", "ROBBY"):
        with pytest.raises(sqlite3.IntegrityError, match="sudah terdaftar"):
            auth.ubah_username(con, ratna["id"], calon)
    assert auth.ambil_user(con, user_id=ratna["id"])["username"] == "ratna"


def test_ubah_username_menolak_user_tidak_ada_atau_nonaktif(con):
    with pytest.raises(LookupError, match="nonaktif atau tidak ada"):
        auth.ubah_username(con, 9999, "baru_ok")
    user = auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    con.execute("UPDATE users SET is_active=0 WHERE id=?", (user["id"],))
    con.commit()
    with pytest.raises(LookupError, match="nonaktif atau tidak ada"):
        auth.ubah_username(con, user["id"], "ratna_baru")


def test_ubah_username_mempertahankan_refresh_token(con):
    auth.buat_user(con, "ratna", "ratna@example.com", "sandi-kuat-8")
    _, sesi_a = auth.masuk(con, "ratna@example.com", "sandi-kuat-8")
    _, sesi_b = auth.masuk(con, "ratna@example.com", "sandi-kuat-8")
    auth.ubah_username(con, sesi_a["user"]["id"], "ratna_v2")
    status_a, baru_a = auth.tukar_refresh_token(con, sesi_a["refresh_token"])
    assert status_a == auth.STATUS_OK
    assert baru_a["user"]["username"] == "ratna_v2"
    assert auth.baca_access_token(baru_a["access_token"])["nama"] == "ratna_v2"
    status_b, _ = auth.tukar_refresh_token(con, sesi_b["refresh_token"])
    assert status_b == auth.STATUS_OK

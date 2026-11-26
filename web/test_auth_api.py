"""Uji endpoint /auth/*, /history, /stats lewat Flask test client.

Jalankan: pytest web/test_auth_api.py -q
DB sementara dibuat dari migrasi penuh (001-010); properti.db sungguhan tidak disentuh.
"""
import os
import re
import sqlite3
import sys

import pytest

BASE = os.path.dirname(os.path.abspath(__file__))
AKAR = os.path.dirname(BASE)
for jalur in (BASE, AKAR):
    if jalur not in sys.path:
        sys.path.insert(0, jalur)

import app as webapp  # noqa: E402
from database import auth  # noqa: E402
from database.migrate import apply as apply_migrations  # noqa: E402

AKUN = {"username": "ratna", "email": "ratna@example.com", "password": "sandi-kuattt"}


@pytest.fixture
def client(tmp_path, monkeypatch):
    db = str(tmp_path / "api.db")
    apply_migrations(db, verbose=False)
    monkeypatch.setattr(webapp, "DB", db)
    monkeypatch.setenv("JWT_SECRET", "rahasia-uji")
    monkeypatch.setenv("ADMIN_EMAIL", "admin@uji.local")
    monkeypatch.setenv("ADMIN_PASSWORD", "sandi-admin-uji")
    con = auth.koneksi(db)
    auth.pastikan_admin(con)  # DB terpasang selalu punya satu akun admin (bootstrap env)
    con.close()
    webapp.app.config.update(TESTING=True)
    return webapp.app.test_client()


def registrasi(client, **akun):
    return client.post("/auth/register", json={**AKUN, **akun})


def sesi(client):
    """Login akun uji -> pasangan token."""
    registrasi(client)
    r = client.post("/auth/login", json={"email": AKUN["email"],
                                         "password": AKUN["password"]})
    return r.get_json()


def bearer(client, token):
    return {"Authorization": f"Bearer {token}"}


# ------------------------------------------------------------------ register/login

def test_register_mengembalikan_token_dan_profil(client):
    r = registrasi(client)
    assert r.status_code == 201
    data = r.get_json()
    assert data["user"]["email"] == AKUN["email"] and data["user"]["role"] == "user"
    assert data["access_token"].count(".") == 2 and data["refresh_token"]
    # kontrak interceptor mobile: expires_in = detik sisa, bukan epoch
    assert data["token_type"] == "Bearer"
    assert abs(data["expires_in"] - auth.TTL_AKSES_DETIK) <= 2  # pembulatan detik
    assert re.fullmatch(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}", data["access_kedaluarsa"])


def test_register_ditolak(client):
    assert registrasi(client, email="bukan-email").status_code == 400
    assert registrasi(client, password="pendek").status_code == 400
    registrasi(client)
    dup = registrasi(client)
    assert dup.status_code == 400 and "sudah terdaftar" in dup.get_json()["error"]


def test_sandi_tersimpan_hasil_bukan_teks_polos(client):
    registrasi(client)
    con = sqlite3.connect(webapp.DB)
    simpan = con.execute("SELECT password_hash FROM users").fetchone()[0]
    con.close()
    assert AKUN["password"] not in simpan and simpan.startswith("scrypt:")


def test_login_salah_dan_benar(client):
    registrasi(client)
    assert client.post("/auth/login", json={"email": AKUN["email"],
                                            "password": "salah"}).status_code == 401
    r = client.post("/auth/login", json={"email": AKUN["email"],
                                         "password": AKUN["password"]})
    assert r.status_code == 200 and r.get_json()["refresh_token"]


def test_login_email_tidak_peka_huruf_besar(client):
    registrasi(client)
    r = client.post("/auth/login", json={"email": "RATNA@Example.com",
                                         "password": AKUN["password"]})
    assert r.status_code == 200


# ------------------------------------------------------------------ refresh / logout

def test_refresh_rotasi_dan_pemakaian_ulang_mencabut_family(client):
    awal = sesi(client)
    r = client.post("/auth/refresh", json={"refresh_token": awal["refresh_token"]})
    assert r.status_code == 200
    lanjut = r.get_json()
    assert lanjut["refresh_token"] != awal["refresh_token"]
    # token lama sudah revoked -> reuse detection, family dicabut
    ulangi = client.post("/auth/refresh", json={"refresh_token": awal["refresh_token"]})
    assert ulangi.status_code == 401 and "dipakai ulang" in ulangi.get_json()["error"]
    mati = client.post("/auth/refresh", json={"refresh_token": lanjut["refresh_token"]})
    assert mati.status_code == 401


def test_refresh_token_asli_tidak_disimpan_di_db(client):
    awal = sesi(client)
    con = sqlite3.connect(webapp.DB)
    hash_db = con.execute("SELECT token_hash FROM refresh_tokens").fetchone()[0]
    con.close()
    assert len(hash_db) == 64 and awal["refresh_token"] not in hash_db


def test_logout_menghentikan_rotasi(client):
    awal = sesi(client)
    assert client.post("/auth/logout", json={"refresh_token": awal["refresh_token"]}
                       ).status_code == 204
    assert client.post("/auth/refresh", json={"refresh_token": awal["refresh_token"]}
                       ).status_code == 401
    assert client.post("/auth/logout", json={"refresh_token": "tak-kenal"}
                       ).status_code == 204


def test_refresh_kosong(client):
    assert client.post("/auth/refresh", json={}).status_code == 401


# ------------------------------------------------------------------ riwayat

def test_history_butuh_token(client):
    assert client.get("/history").status_code == 401
    assert client.post("/history", json={"lokasi": "Surabaya", "luas_m2": 100,
                                         "estimasi_harga": 3e8}).status_code == 401
    assert client.get("/history", headers=bearer(client, "abc.def.ghi")).status_code == 401


def test_history_menyimpan_dan_membaca_milik_sendiri(client):
    token = sesi(client)["access_token"]
    kirim = client.post("/history", json={
        "lokasi": "Surabaya", "luas_m2": 120, "jumlah_kamar": 3,
        "jumlah_kamar_mandi": 2, "usia_bangunan": 10,
        "estimasi_harga_rupiah": 750000000, "kategori_harga": "Mahal",
        "confidence": 0.72}, headers=bearer(client, token))
    assert kirim.status_code == 201
    tersimpan = kirim.get_json()
    assert tersimpan["estimasi_harga"] == 750000000
    assert tersimpan["provinsi"] == "Jawa Timur"  # join cities, bukan kiriman client
    daftar = client.get("/history", headers=bearer(client, token)).get_json()
    assert daftar["total"] == 1 and daftar["items"][0]["id"] == tersimpan["id"]


def test_history_terisolasi_antar_user(client):
    token_a = sesi(client)["access_token"]
    registrasi(client, username="budi", email="budi@example.com")
    token_b = client.post("/auth/login", json={"email": "budi@example.com",
                                               "password": AKUN["password"]}
                          ).get_json()["access_token"]
    id_a = client.post("/history", json={"lokasi": "Bekasi", "luas_m2": 90,
                                         "estimasi_harga": 4e8},
                       headers=bearer(client, token_a)).get_json()["id"]
    assert client.get("/history", headers=bearer(client, token_b)).get_json()["total"] == 0
    # milik user lain -> 404, bukan 204: keberadaan baris tidak dibocorkan
    assert client.delete(f"/history/{id_a}",
                         headers=bearer(client, token_b)).status_code == 404
    assert client.delete(f"/history/{id_a}",
                         headers=bearer(client, token_a)).status_code == 204


def test_history_menolak_angka_rusak(client):
    token = sesi(client)["access_token"]
    salah = [
        {"lokasi": "Surabaya", "luas_m2": "seratus", "estimasi_harga": 3e8},
        {"lokasi": "", "luas_m2": 100, "estimasi_harga": 3e8},
        {"lokasi": "Surabaya", "luas_m2": 100},
        {"lokasi": "Surabaya", "luas_m2": -5, "estimasi_harga": 3e8},
    ]
    for p in salah:
        assert client.post("/history", json=p,
                           headers=bearer(client, token)).status_code == 400


def test_history_kota_tidak_dikenal_tetap_tersimpan(client):
    token = sesi(client)["access_token"]
    r = client.post("/history", json={"lokasi": "Negeri Antah Berantah", "luas_m2": 100,
                                      "estimasi_harga": 3e8},
                    headers=bearer(client, token))
    assert r.status_code == 201 and r.get_json()["city_id"] is None


def test_history_rentang_string_cloud_diabaikan(client):
    token = sesi(client)["access_token"]
    r = client.post("/history", json={"lokasi": "Surabaya", "luas_m2": 100,
                                      "estimasi_harga": 3e8,
                                      "rentang_bawah": "Rp 225 Juta",
                                      "rentang_atas": 375000000},
                    headers=bearer(client, token))
    isi = r.get_json()
    assert isi["rentang_bawah"] is None and isi["rentang_atas"] == 375000000


def test_history_paginasi(client):
    token = sesi(client)["access_token"]
    for i in range(3):
        client.post("/history", json={"lokasi": "Surabaya", "luas_m2": 100 + i,
                                      "estimasi_harga": 3e8},
                    headers=bearer(client, token))
    halaman = client.get("/history?limit=2", headers=bearer(client, token)).get_json()
    assert halaman["total"] == 3 and len(halaman["items"]) == 2
    sisa = client.get("/history?limit=2&offset=2",
                      headers=bearer(client, token)).get_json()
    assert len(sisa["items"]) == 1
    assert client.get("/history?limit=abc",
                      headers=bearer(client, token)).status_code == 400


# ------------------------------------------------------------------ admin + stats

def test_panel_admin_login_dari_tabel_users(client):
    r = client.post("/admin/login", data={"password": "sandi-admin-uji"},
                    follow_redirects=False)
    assert r.status_code == 302 and r.headers["Location"].endswith("/admin")
    assert client.get("/stats").status_code == 200  # sesi cookie ikut menerima
    assert client.get("/admin/logout").status_code == 302


def test_panel_admin_menolak_sandi_salah(client):
    r = client.post("/admin/login", data={"password": "bukan-itu"})
    assert r.status_code == 401 and "Email atau kata sandi salah" in r.get_data(as_text=True)


def test_akun_user_tidak_bisa_masuk_panel_admin(client):
    registrasi(client)
    r = client.post("/admin/login", data={"email": AKUN["email"],
                                          "password": AKUN["password"]})
    assert r.status_code == 401


def test_stats_khusus_role_admin(client):
    token = sesi(client)["access_token"]
    client.post("/history", json={"lokasi": "Surabaya", "luas_m2": 100,
                                  "estimasi_harga": 3e8, "kategori_harga": "Murah"},
                headers=bearer(client, token))
    ditolak = client.get("/stats", headers=bearer(client, token))
    assert ditolak.status_code == 403 and "role admin" in ditolak.get_json()["error"]
    admin = client.post("/auth/login", json={"email": "admin@uji.local",
                                             "password": "sandi-admin-uji"}).get_json()
    r = client.get("/stats", headers=bearer(client, admin["access_token"]))
    assert r.status_code == 200
    isi = r.get_json()
    assert isi["akun"]["admin"] == 1 and isi["dataset"]["total"] == 0
    assert isi["prediksi"]["total"] == 1 and isi["sesi_aktif"] >= 1
    assert isi["riwayat_kategori"][0] == {"kategori": "Murah", "jumlah": 1}
    assert isi["riwayat_kota_teratas"][0]["lokasi"] == "Surabaya"


def test_stats_menolak_token_palsu(client):
    assert client.get("/stats", headers=bearer(client, "x.y.z")).status_code == 401
    assert client.get("/stats").status_code == 401

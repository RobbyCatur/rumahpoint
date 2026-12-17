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
    terkirim = []

    def kirim_palsu(email, kode, purpose):
        terkirim.append({"email": email, "kode": kode, "purpose": purpose})

    monkeypatch.setattr(webapp, "kirim_kode_email", kirim_palsu)
    webapp.app.config.update(TESTING=True)
    c = webapp.app.test_client()
    c.terkirim = terkirim
    return c


def registrasi(client, **akun):
    return client.post("/auth/register", json={**AKUN, **akun})


def kode_terakhir(client, email):
    for item in reversed(client.terkirim):
        if item["email"] == email.lower():
            return item["kode"]
    raise AssertionError(f"tidak ada kode email untuk {email}")


def verifikasi_email(client, email=AKUN["email"]):
    return client.post("/auth/verify-email", json={
        "email": email, "kode": kode_terakhir(client, email)})


def sesi(client, **akun):
    """Daftar + verifikasi akun uji -> pasangan token."""
    email = (akun.get("email") or AKUN["email"]).lower()
    registrasi(client, **akun)
    r = verifikasi_email(client, email)
    assert r.status_code == 200, r.get_json()
    return r.get_json()


def bearer(client, token):
    return {"Authorization": f"Bearer {token}"}


def test_account_sync_isolasi_akun_idempotensi_dan_tombstone(client):
    a = sesi(client)
    b = sesi(client, username="ayu", email="ayu@example.com", password="sandikuat-lagi")
    operation = {
        "id": "op:history:1",
        "kind": "history",
        "key": "local:one",
        "value": {
            "clientId": "local:one", "luasM2": 100.5, "luasBangunan": 80,
            "jumlahKamar": 3, "jumlahKamarMandi": 2, "usiaBangunan": 0,
            "kondisi": "Baru", "lokasi": "Bekasi", "provinsi": "Jawa Barat",
            "lokasiDidukung": True, "estimasiHarga": 500000000,
            "estimasiString": "Rp500 juta", "rentangBawah": "", "rentangAtas": "",
            "kategori": "Murah", "confidence": 0.9,
            "createdAt": "2026-12-10T00:00:00Z",
        },
        "deleted": False,
    }
    headers_a = bearer(client, a["access_token"])
    headers_b = bearer(client, b["access_token"])

    first = client.post("/account/sync", json={"operations": [operation]}, headers=headers_a)
    assert first.status_code == 200, first.get_json()
    assert first.get_json()["ack"] == [operation["id"]]
    assert client.get("/history", headers=headers_a).get_json()["total"] == 1
    assert client.get("/history", headers=headers_b).get_json()["total"] == 0

    retry = client.post("/account/sync", json={"operations": [operation]}, headers=headers_a)
    assert retry.status_code == 200
    assert retry.get_json()["ack"] == [operation["id"]]
    assert client.get("/history", headers=headers_a).get_json()["total"] == 1

    tombstone = {**operation, "id": "op:history:delete", "value": None, "deleted": True}
    deleted = client.post("/account/sync", json={"operations": [tombstone]}, headers=headers_a)
    assert deleted.status_code == 200
    assert client.get("/history", headers=headers_a).get_json()["total"] == 0
    assert client.get("/account/sync", headers=headers_b).status_code == 405


def test_account_sync_requires_authenticated_user(client):
    response = client.post("/account/sync", json={"cursor": 0, "operations": []})
    assert response.status_code == 401


# ------------------------------------------------------------------ register/login

def test_register_mengirim_kode_tanpa_sesi(client):
    r = registrasi(client)
    assert r.status_code == 201
    data = r.get_json()
    assert data["status"] == "verifikasi_dikirim"
    assert data["email"] == AKUN["email"]
    assert "access_token" not in data
    assert client.terkirim[-1]["purpose"] == "daftar"
    assert len(client.terkirim[-1]["kode"]) == 6

    # akun belum boleh login sebelum kode diverifikasi
    belum = client.post("/auth/login", json={"email": AKUN["email"],
                                             "password": AKUN["password"]})
    assert belum.status_code == 403
    assert belum.get_json()["code"] == "email_belum_diverifikasi"

    verif = verifikasi_email(client)
    assert verif.status_code == 200
    sesi_data = verif.get_json()
    assert sesi_data["user"]["email"] == AKUN["email"]
    assert sesi_data["user"]["role"] == "user"
    assert sesi_data["access_token"].count(".") == 2 and sesi_data["refresh_token"]
    # kontrak interceptor mobile: expires_in = detik sisa, bukan epoch
    assert sesi_data["token_type"] == "Bearer"
    assert abs(sesi_data["expires_in"] - auth.TTL_AKSES_DETIK) <= 2
    assert re.fullmatch(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}",
                        sesi_data["access_kedaluarsa"])


def test_register_kode_salah_dan_kedaluwarsa(client):
    assert registrasi(client).status_code == 201
    kode = kode_terakhir(client, AKUN["email"])
    salah = client.post("/auth/verify-email", json={
        "email": AKUN["email"], "kode": "000000" if kode != "000000" else "111111"})
    assert salah.status_code == 400 and "kode salah" in salah.get_json()["error"]
    benar = verifikasi_email(client)
    assert benar.status_code == 200
    # kode sekali pakai
    ulang = client.post("/auth/verify-email", json={
        "email": AKUN["email"], "kode": kode})
    assert ulang.status_code == 400


def test_register_ditolak(client):
    assert registrasi(client, email="bukan-email").status_code == 400
    assert registrasi(client, password="pendek").status_code == 400
    assert registrasi(client).status_code == 201
    dup = registrasi(client)
    assert dup.status_code == 400 and "sudah terdaftar" in dup.get_json()["error"]


def test_kirim_ulang_kode_membatalkan_kode_lama(client):
    assert registrasi(client).status_code == 201
    lama = kode_terakhir(client, AKUN["email"])
    r = client.post("/auth/resend-code", json={"email": AKUN["email"],
                                               "purpose": "daftar"})
    assert r.status_code == 200
    baru = kode_terakhir(client, AKUN["email"])
    assert baru != lama
    salah = client.post("/auth/verify-email", json={"email": AKUN["email"],
                                                    "kode": lama})
    assert salah.status_code == 400
    assert verifikasi_email(client).status_code == 200


def test_lupa_sandi_dan_reset_mencabut_sesi(client):
    s = sesi(client)
    r = client.post("/auth/forgot-password", json={"email": AKUN["email"]})
    assert r.status_code == 200
    assert client.terkirim[-1]["purpose"] == "lupa_sandi"
    kode = kode_terakhir(client, AKUN["email"])
    reset = client.post("/auth/reset-password", json={
        "email": AKUN["email"], "kode": kode, "password_baru": "sandi-baru-99"})
    assert reset.status_code == 200
    # semua sesi perangkat dicabut
    assert client.post("/auth/refresh", json={
        "refresh_token": s["refresh_token"]}).status_code == 401
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": AKUN["password"]}).status_code == 401
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": "sandi-baru-99"}).status_code == 200


def test_lupa_sandi_email_tak_dikenal_tetap_generik(client):
    r = client.post("/auth/forgot-password", json={"email": "tidak-ada@uji.local"})
    assert r.status_code == 200
    assert r.get_json()["status"] == "dikirim_jika_terdaftar"
    assert client.terkirim == []


def test_register_gagal_kirim_email_tidak_tinggalkan_akun(client, monkeypatch):
    def gagal(*args, **kwargs):
        raise webapp.MailError("smtp mati")

    monkeypatch.setattr(webapp, "kirim_kode_email", gagal)
    r = registrasi(client)
    assert r.status_code == 503
    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM users WHERE email=?",
                       (AKUN["email"],)).fetchone()[0] == 0
    con.close()


def test_google_membuat_akun_dan_menautkan_email(client, monkeypatch):
    monkeypatch.setattr(webapp, "verifikasi_id_token", lambda token: {
        "sub": "google-sub-1", "email": "baru@uji.local",
        "email_verified": True, "name": "Nama Baru"})
    r = client.post("/auth/google", json={"id_token": "token-uji"})
    assert r.status_code == 200
    data = r.get_json()
    assert data["user"]["email"] == "baru@uji.local"
    assert data["user"]["email_verified"] is True
    assert data["access_token"] and data["refresh_token"]

    # login kedua memakai sub yang sama, bukan membuat akun baru
    r2 = client.post("/auth/google", json={"id_token": "token-uji"})
    assert r2.status_code == 200
    assert r2.get_json()["user"]["id"] == data["user"]["id"]

    # email lokal yang sudah terverifikasi ditautkan, bukan diduplikasi
    monkeypatch.setattr(webapp, "verifikasi_id_token", lambda token: {
        "sub": "google-sub-2", "email": AKUN["email"],
        "email_verified": True, "name": "Ratna"})
    lokal = sesi(client)
    r3 = client.post("/auth/google", json={"id_token": "token-uji"})
    assert r3.status_code == 200
    assert r3.get_json()["user"]["id"] == lokal["user"]["id"]


def test_google_menolak_token_salah_dan_admin(client, monkeypatch):
    monkeypatch.setattr(webapp, "verifikasi_id_token", lambda token: {
        "sub": "google-admin", "email": "admin@uji.local",
        "email_verified": True, "name": "Admin"})
    assert client.post("/auth/google", json={"id_token": "x"}).status_code == 409

    def tolak(token):
        raise webapp.GoogleAuthError("token palsu")

    monkeypatch.setattr(webapp, "verifikasi_id_token", tolak)
    assert client.post("/auth/google", json={"id_token": "x"}).status_code == 401


def test_sandi_tersimpan_hasil_bukan_teks_polos(client):
    registrasi(client)
    con = sqlite3.connect(webapp.DB)
    simpan = con.execute("SELECT password_hash FROM users").fetchone()[0]
    con.close()
    assert AKUN["password"] not in simpan and simpan.startswith("scrypt:")


def test_login_salah_dan_benar(client):
    registrasi(client)
    verifikasi_email(client)
    assert client.post("/auth/login", json={"email": AKUN["email"],
                                            "password": "salah"}).status_code == 401
    r = client.post("/auth/login", json={"email": AKUN["email"],
                                         "password": AKUN["password"]})
    assert r.status_code == 200 and r.get_json()["refresh_token"]


def test_login_email_tidak_peka_huruf_besar(client):
    registrasi(client)
    verifikasi_email(client)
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
    assert tersimpan["usia_bangunan"] == 10  # metadata riwayat tetap diterima
    assert tersimpan["provinsi"] == "Jawa Timur"  # join cities, bukan kiriman client
    daftar = client.get("/history", headers=bearer(client, token)).get_json()
    assert daftar["total"] == 1 and daftar["items"][0]["id"] == tersimpan["id"]


def test_history_terisolasi_antar_user(client):
    token_a = sesi(client)["access_token"]
    registrasi(client, username="budi", email="budi@example.com")
    verifikasi_email(client, "budi@example.com")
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

def test_history_menandai_sumber_budget(client):
    token = sesi(client)["access_token"]
    headers = bearer(client, token)
    # Tanpa `sumber` (klien lama) tetap dianggap prediksi.
    lama = client.post("/history", json={"lokasi": "Bekasi", "luas_m2": 100,
                                        "estimasi_harga": 5e8},
                       headers=headers).get_json()
    assert lama["sumber"] == "prediksi" and lama["budget"] is None

    baru = client.post("/history", json={"lokasi": "Bekasi", "luas_m2": 100,
                                        "estimasi_harga": 480000000,
                                        "sumber": "budget", "budget": 500000000},
                       headers=headers)
    assert baru.status_code == 201
    isi = baru.get_json()
    assert isi["sumber"] == "budget" and isi["budget"] == 500000000

    # `sumber` di luar dua nilai yang dikenal ditolak, bukan disimpan diam-diam.
    assert client.post("/history", json={"lokasi": "Bekasi", "luas_m2": 100,
                                        "estimasi_harga": 5e8,
                                        "sumber": "kamera"},
                       headers=headers).status_code == 400
    assert client.post("/history", json={"lokasi": "Bekasi", "luas_m2": 100,
                                        "estimasi_harga": 5e8,
                                        "sumber": "budget", "budget": -1},
                       headers=headers).status_code == 400

def test_sync_menyimpan_sumber_dan_budget(client):
    token = sesi(client)["access_token"]
    headers = bearer(client, token)
    catatan = {
        "clientId": "local:uji-budget", "luasM2": 100, "luasBangunan": 80,
        "jumlahKamar": 5, "jumlahKamarMandi": 3, "usiaBangunan": 0,
        "kondisi": "Baru", "lokasi": "Bekasi", "provinsi": "Jawa Barat",
        "lokasiDidukung": True, "estimasiHarga": 480000000,
        "estimasiString": "", "rentangBawah": "", "rentangAtas": "",
        "kategori": "Murah", "confidence": 0.8,
        "createdAt": "2026-12-13T02:00:00Z", "sumber": "budget",
        "budget": 500000000,
    }
    r = client.post("/account/sync", json={"operations": [{
        "id": "op-budget", "kind": "history",
        "key": "local:uji-budget", "value": catatan, "deleted": False}]},
        headers=headers)
    assert r.status_code == 200, r.get_json()
    item = client.get("/history", headers=headers).get_json()["items"][0]
    assert item["sumber"] == "budget" and item["budget"] == 500000000

    # Sumber yang tidak dikenal ditolak validasi, bukan masuk DB.
    salah = dict(catatan, clientId="local:uji-x", sumber="lain")
    r = client.post("/account/sync", json={"operations": [{
        "id": "op-x", "kind": "history",
        "key": "local:uji-x", "value": salah, "deleted": False}]},
        headers=headers)
    assert r.status_code == 400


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
    verifikasi_email(client)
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


def test_stats_menyertakan_sinyal_sesi(client):
    s = sesi(client)
    admin = client.post("/auth/login", json={"email": "admin@uji.local",
                                             "password": "sandi-admin-uji"}).get_json()
    isi = client.get("/stats", headers=bearer(
        client, admin["access_token"])).get_json()
    assert isi["sesi_aktif"] >= 2 and isi["sesi_sinyal_berubah"] == 0
    assert s["user"]["role"] == "user"


# ------------------------------------------------------------------ rate-limit (011)

def test_rate_limit_login_429(client):
    registrasi(client)
    for _ in range(5):
        r = client.post("/auth/login", json={"email": AKUN["email"],
                                             "password": "salah-salah"})
        assert r.status_code == 401
    r = client.post("/auth/login", json={"email": AKUN["email"],
                                         "password": "salah-salah"})
    assert r.status_code == 429
    assert int(r.headers["Retry-After"]) > 0
    # sandi benar pun ditahan sampai jendela berakhir
    r = client.post("/auth/login", json={"email": AKUN["email"],
                                         "password": AKUN["password"]})
    assert r.status_code == 429


def test_rate_limit_daftar_429(client):
    for i in range(5):
        r = client.post("/auth/register", json={
            "username": f"akun{i}", "email": f"akun{i}@uji.local",
            "password": "sandi-kuat-8"})
        assert r.status_code == 201
    r = client.post("/auth/register", json={
        "username": "akun6", "email": "akun6@uji.local",
        "password": "sandi-kuat-8"})
    assert r.status_code == 429 and "pendaftaran" in r.get_json()["error"]


# ------------------------------------------------------------------ ubah sandi & sesi

def test_ubah_sandi_verify_lama_dan_cabut_sesi(client):
    s = sesi(client)
    h = bearer(client, s["access_token"])
    salah = client.post("/auth/change-password", headers=h, json={
        "password_lama": "bukan-sandi", "password_baru": "sandi-baru-99"})
    assert salah.status_code == 401
    r = client.post("/auth/change-password", headers=h, json={
        "password_lama": AKUN["password"], "password_baru": "sandi-baru-99"})
    assert r.status_code == 200 and r.get_json()["status"] == "ok"
    # ganti sandi = semua sesi mati, termasuk refresh token yang dipegang klien
    assert client.post("/auth/refresh", json={
        "refresh_token": s["refresh_token"]}).status_code == 401
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": AKUN["password"]}).status_code == 401
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": "sandi-baru-99"}).status_code == 200


def test_daftar_dan_cabut_sesi_perangkat(client):
    s = sesi(client)
    s2 = client.post("/auth/login", json={"email": AKUN["email"],
                                          "password": AKUN["password"]}).get_json()
    h = bearer(client, s["access_token"])
    r = client.get("/auth/sessions", headers=h,
                   query_string={"family_id": s["family_id"]})
    assert r.status_code == 200
    items = r.get_json()["items"]
    # verifikasi email membuka satu sesi, login di test ini menambah satu lagi.
    assert len(items) == 2
    assert sum(1 for i in items if i["sesi_ini"]) == 1
    target = next(i for i in items if i["family_id"] == s2["family_id"])
    assert client.delete(f"/auth/sessions/{target['id']}", headers=h).status_code == 204
    assert len(client.get("/auth/sessions", headers=h).get_json()["items"]) == 1
    assert client.post("/auth/refresh", json={
        "refresh_token": s2["refresh_token"]}).status_code == 401


def test_cabut_sesi_lain_menetapkan_sesi_aktif(client):
    s = sesi(client)
    client.post("/auth/login", json={"email": AKUN["email"],
                                     "password": AKUN["password"]})
    h = bearer(client, s["access_token"])
    r = client.delete("/auth/sessions", headers=h,
                      query_string={"kecuali_family": s["family_id"]})
    assert r.get_json()["dicabut"] == 1
    items = client.get("/auth/sessions", headers=h).get_json()["items"]
    assert len(items) == 1 and items[0]["family_id"] == s["family_id"]


def test_sesi_user_lain_tidak_bisa_dicabut(client):
    s = sesi(client)
    client.post("/auth/register", json={
        "username": "lain", "email": "lain@uji.local", "password": "sandi-kuat-8"})
    verifikasi_email(client, "lain@uji.local")
    lain = client.post("/auth/login", json={
        "email": "lain@uji.local", "password": "sandi-kuat-8"}).get_json()
    id_sesi = client.get("/auth/sessions", headers=bearer(
        client, s["access_token"])).get_json()["items"][0]["id"]
    r = client.delete(f"/auth/sessions/{id_sesi}", headers=bearer(
        client, lain["access_token"]))
    assert r.status_code == 404
    assert client.post("/auth/refresh", json={
        "refresh_token": s["refresh_token"]}).status_code == 200


# ------------------------------------------------------------------ ubah profil (/auth/profile)

def test_patch_profile_menolak_tanpa_atau_token_tidak_sah(client):
    assert client.patch("/auth/profile", json={"username": "baru_ok"}).status_code == 401
    assert client.patch("/auth/profile", headers=bearer(client, "abc.def.ghi"),
                        json={"username": "baru_ok"}).status_code == 401
    s = sesi(client)
    con = auth.koneksi(webapp.DB)
    con.execute("UPDATE users SET is_active=0 WHERE id=?", (s["user"]["id"],))
    con.commit()
    con.close()
    assert client.patch("/auth/profile", headers=bearer(client, s["access_token"]),
                        json={"username": "baru_ok"}).status_code == 401


def test_patch_profile_ubah_username_sukses_dan_refresh_sinkron(client):
    s = sesi(client)
    s2 = client.post("/auth/login", json={"email": AKUN["email"],
                                          "password": AKUN["password"]}).get_json()
    r = client.patch("/auth/profile", headers=bearer(client, s["access_token"]),
                     json={"username": "  ratna.baru  "})
    assert r.status_code == 200
    data = r.get_json()
    assert set(data.keys()) == {
        "user", "token_type", "access_token", "expires_in", "access_kedaluarsa"}
    assert data["token_type"] == "Bearer"
    assert data["user"]["username"] == "ratna.baru"
    assert abs(data["expires_in"] - auth.TTL_AKSES_DETIK) <= 2
    assert re.fullmatch(r"\d{4}-\d{2}-\d{2} \d{2}:\d{2}:\d{2}",
                        data["access_kedaluarsa"])
    klaim = auth.baca_access_token(data["access_token"])
    assert klaim["nama"] == "ratna.baru" and klaim["sub"] == str(s["user"]["id"])

    con = auth.koneksi(webapp.DB)
    assert auth.ambil_user(con, user_id=s["user"]["id"])["username"] == "ratna.baru"
    con.close()

    ref = client.post("/auth/refresh", json={"refresh_token": s["refresh_token"]})
    assert ref.status_code == 200
    ref_data = ref.get_json()
    assert ref_data["user"]["username"] == "ratna.baru"
    assert auth.baca_access_token(ref_data["access_token"])["nama"] == "ratna.baru"
    assert client.post("/auth/refresh", json={
        "refresh_token": s2["refresh_token"]}).status_code == 200


def test_patch_profile_ubah_kapitalisasi_milik_sendiri(client):
    s = sesi(client)
    r = client.patch("/auth/profile", headers=bearer(client, s["access_token"]),
                     json={"username": "Ratna"})
    assert r.status_code == 200
    data = r.get_json()
    assert data["user"]["username"] == "Ratna"
    assert auth.baca_access_token(data["access_token"])["nama"] == "Ratna"


def test_patch_profile_menolak_payload_dan_format_salah(client):
    s = sesi(client)
    h = bearer(client, s["access_token"])
    for payload_salah in (
        {}, {"username": None}, {"username": 123}, {"username": True},
        {"username": "ab"}, {"username": "a" * 31},
        {"username": "ratna baru"}, {"username": "ratna!"}, ["ratna"],
    ):
        r = client.patch("/auth/profile", headers=h, json=payload_salah)
        assert r.status_code == 400 and "error" in r.get_json()


def test_patch_profile_menolak_bentrok_username_409(client):
    s = sesi(client)
    sesi(client, username="Budi", email="budi@example.com", password="sandi-kuat-8")
    r = client.patch("/auth/profile", headers=bearer(client, s["access_token"]),
                     json={"username": "budi"})
    assert r.status_code == 409
    assert r.get_json()["error"] == "username sudah terdaftar"
    con = auth.koneksi(webapp.DB)
    assert auth.ambil_user(con, user_id=s["user"]["id"])["username"] == "ratna"
    con.close()


def test_patch_profile_cors_preflight_mengizinkan_patch(client):
    r = client.options("/auth/profile", headers={
        "Origin": "https://rumahpoint.soraven.web.id",
        "Access-Control-Request-Method": "PATCH",
        "Access-Control-Request-Headers": "Authorization,Content-Type",
    })
    assert r.status_code in (200, 204)
    assert "PATCH" in r.headers.get("Access-Control-Allow-Methods", "")
    assert r.headers.get("Access-Control-Allow-Origin") in (
        "*", "https://rumahpoint.soraven.web.id")


# ------------------------------------------------------------------ kelola akun admin

def admin_token(client):
    return client.post("/auth/login", json={"email": "admin@uji.local",
                                            "password": "sandi-admin-uji"}).get_json()["access_token"]


def test_admin_kelola_pengguna_dan_dampak_deaktivasi(client):
    s = sesi(client)
    uid, ha = s["user"]["id"], bearer(client, admin_token(client))
    r = client.get("/api/users", headers=ha)
    assert r.status_code == 200 and r.get_json()["total"] >= 2
    # user biasa dilarang melihat daftar akun
    assert client.get("/api/users", headers=bearer(
        client, s["access_token"])).status_code == 403
    # nonaktif: token langsung kehilangan akses & refresh token ikut dicabut
    r = client.patch(f"/api/users/{uid}", headers=ha, json={"is_active": False})
    assert r.status_code == 200 and r.get_json()["is_active"] is False
    assert client.get("/history", headers=bearer(
        client, s["access_token"])).status_code == 401
    assert client.post("/auth/refresh", json={
        "refresh_token": s["refresh_token"]}).status_code == 401
    # admin tidak boleh menonaktifkan akunnya sendiri
    r = client.patch("/api/users/1", headers=ha, json={"is_active": False})
    assert r.status_code == 409


def test_admin_reset_sandi_tanpa_email(client):
    s = sesi(client)
    r = client.post(f"/api/users/{s['user']['id']}/reset-password",
                    headers=bearer(client, admin_token(client)))
    assert r.status_code == 200
    sementara = r.get_json()["password_sementara"]
    assert len(sementara) >= 8
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": AKUN["password"]}).status_code == 401
    assert client.post("/auth/login", json={
        "email": AKUN["email"], "password": sementara}).status_code == 200


def test_admin_akun_tidak_ada(client):
    ha = bearer(client, admin_token(client))
    assert client.get("/api/users", headers=ha).status_code == 200
    assert client.patch("/api/users/999", headers=ha,
                        json={"is_active": False}).status_code == 404
    assert client.post("/api/users/999/reset-password", headers=ha).status_code == 404
    assert client.patch("/api/users/1", headers=ha,
                        json={"is_active": "iya"}).status_code == 400


# ------------------------------------------------- validasi data latih (panel admin)
# Batasnya sama dengan ml/train.py + database/seed.py: baris di luar batas dibuang saat
# latih, jadi menolaknya di pintu masuk lebih jujur daripada menyimpannya lalu hilang.

def _data_latih(**ubah):
    """Payload form tambah data latih yang sah; `ubah` menimpa kolom tertentu."""
    return {"lokasi": "Bekasi", "luas_m2": "120", "luas_bangunan": "90",
            "jumlah_kamar": "3", "jumlah_kamar_mandi": "2",
            "harga": "900000000", **ubah}


def _masuk_panel(client):
    r = client.post("/admin/login", data={"password": "sandi-admin-uji"})
    assert r.status_code == 302
    halaman = client.get("/admin")
    assert halaman.status_code == 200
    token = re.search(
        r'<meta\s+name="csrf-token"\s+content="([^"]+)"',
        halaman.get_data(as_text=True),
    )
    assert token is not None
    client.environ_base["HTTP_X_CSRF_TOKEN"] = token.group(1)


def _hitung_properti():
    con = auth.koneksi(webapp.DB)
    n = con.execute("SELECT COUNT(*) c FROM properti").fetchone()["c"]
    con.close()
    return n


def test_tambah_data_latih_sah(client):
    _masuk_panel(client)
    sebelum = _hitung_properti()
    r = client.post("/properti", data=_data_latih())
    assert r.status_code == 302
    assert _hitung_properti() == sebelum + 1


def test_tambah_data_latih_menolak_bukan_angka(client):
    """Dulu 'abc' lolos ke float() dan menghasilkan 500, bukan 400."""
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(luas_m2="abc"))
    assert r.status_code == 400 and "luas_m2" in r.get_data(as_text=True)


def test_tambah_data_latih_menolak_luas_terlalu_kecil(client):
    """'1.600' dinormalkan browser jadi '1.6' -> dulu tersimpan 1,6 m2 lalu dibuang
    saat latih tanpa peringatan. Pemeriksaan rentang menangkapnya di pintu masuk."""
    _masuk_panel(client)
    sebelum = _hitung_properti()
    r = client.post("/properti", data=_data_latih(luas_m2="1.600"))
    assert r.status_code == 400 and "minimal 10" in r.get_data(as_text=True)
    assert _hitung_properti() == sebelum


def test_tambah_data_latih_menolak_harga_per_m2_ekstrem(client):
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(luas_m2="20", harga="99000000000"))
    assert r.status_code == 400 and "harga per m2" in r.get_data(as_text=True)


def test_tambah_data_latih_menolak_kamar_tidak_masuk_akal(client):
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(jumlah_kamar="405000000"))
    assert r.status_code == 400 and "maksimal" in r.get_data(as_text=True)


def test_tambah_data_latih_menolak_kamar_pecahan(client):
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(jumlah_kamar="2.5"))
    assert r.status_code == 400 and "bilangan bulat" in r.get_data(as_text=True)


def test_penolakan_form_kembali_ke_halaman_dengan_banner(client):
    """Admin yang salah ketik tidak boleh melihat JSON mentah di tab browser."""
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(luas_m2="1.6"))
    assert r.status_code == 400
    assert r.headers["Content-Type"].startswith("text/html")
    html = r.get_data(as_text=True)
    assert 'class="callout callout--danger"' in html
    assert "Data belum tersimpan." in html
    assert "minimal 10" in html


def test_penolakan_form_mempertahankan_isian(client):
    """Isian yang tadi diketik dikembalikan, jadi admin tidak mengetik ulang 7 kolom."""
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(
        luas_m2="1.6", harga="900000000", jumlah_kamar="3"))
    html = r.get_data(as_text=True)
    assert 'value="1.6"' in html
    assert 'value="900000000"' in html
    assert 'value="3"' in html


def test_penolakan_api_tetap_json(client):
    """Pemanggil API (JSON, bukan formulir) tetap menerima JSON, bukan HTML."""
    r = client.post("/properti", json=_data_latih(luas_m2="1.6"),
                    headers=bearer(client, admin_token(client)))
    assert r.status_code == 400
    assert r.headers["Content-Type"].startswith("application/json")
    assert "minimal 10" in r.get_json()["error"]


def test_kota_tidak_dikenal_beda_bentuk_per_pemakai(client):
    """Formulir: banner HTML. API: JSON lengkap dengan daftar kota yang didukung."""
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(lokasi="Atlantis"))
    assert r.status_code == 400
    assert r.headers["Content-Type"].startswith("text/html")
    assert "tidak didukung" in r.get_data(as_text=True)
    r = client.post("/properti", json=_data_latih(lokasi="Atlantis"),
                    headers=bearer(client, admin_token(client)))
    assert r.status_code == 400
    assert r.get_json()["error"] == "kota tidak didukung"
    assert "Bekasi" in r.get_json()["didukung"]


def test_tambah_data_latih_mengabaikan_usia_bangunan(client):
    """Form/API lama boleh masih mengirim usia_bangunan; nilainya diabaikan."""
    _masuk_panel(client)
    r = client.post("/properti", data=_data_latih(usia_bangunan="9"))
    assert r.status_code == 302
    con = auth.koneksi(webapp.DB)
    baris = con.execute(
        "SELECT usia_bangunan FROM properti WHERE sumber='manual-web' ORDER BY id DESC LIMIT 1"
    ).fetchone()
    con.close()
    assert baris is not None and baris["usia_bangunan"] is None

def test_ubah_data_latih_menolak_nilai_tidak_sah(client):
    """PUT memvalidasi keadaan akhir (kolom lain diisi nilai lama) dan tidak menulis."""
    _masuk_panel(client)
    client.post("/properti", data=_data_latih())
    con = auth.koneksi(webapp.DB)
    pid = con.execute("SELECT MAX(id) id FROM properti").fetchone()["id"]
    con.close()
    r = client.put(f"/api/properti/{pid}", json={"luas_m2": 5})
    assert r.status_code == 400 and "minimal 10" in r.get_json()["error"]
    con = auth.koneksi(webapp.DB)
    assert con.execute("SELECT luas_m2 FROM properti WHERE id=?",
                       (pid,)).fetchone()[0] == 120
    con.close()


def test_ubah_data_latih_menolak_id_tidak_ada(client):
    _masuk_panel(client)
    r = client.put("/api/properti/999999", json={"luas_m2": 120})
    assert r.status_code == 404


def test_sesi_panel_cookie_mati_setelah_dinonaktifkan(client):
    r = client.post("/admin/login", data={"email": "admin@uji.local",
                                          "password": "sandi-admin-uji"})
    assert r.status_code == 302
    assert client.get("/admin").status_code == 200
    con = auth.koneksi(webapp.DB)
    con.execute("UPDATE users SET is_active=0 WHERE email='admin@uji.local'")
    con.commit()
    con.close()
    r = client.get("/admin")
    assert r.status_code == 302 and "/admin/login" in r.headers["Location"]


def test_header_keamanan_dan_cookie(client):
    r = client.get("/")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert r.headers["X-Frame-Options"] == "DENY"
    assert r.headers["Referrer-Policy"] == "same-origin"
    r = client.post("/admin/login", data={"email": "admin@uji.local",
                                          "password": "sandi-admin-uji"})
    cookie = r.headers.get("Set-Cookie", "")
    assert "HttpOnly" in cookie and "SameSite=Lax" in cookie

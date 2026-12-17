"""Uji komprehensif seluruh halaman dan aksi Panel Admin Rumah Point.

Jalankan: pytest web/test_admin_panel.py -q
Seluruh pengujian menggunakan SQLite sementara (`tmp_path`) dan monkeypatch
`webapp.DB`; `database/properti.db` asli tidak pernah disentuh.
"""
from html.parser import HTMLParser
import io
import os
import re
import sqlite3
import sys
from urllib.parse import urlparse

import pytest

BASE = os.path.dirname(os.path.abspath(__file__))
AKAR = os.path.dirname(BASE)
for jalur in (BASE, AKAR):
    if jalur not in sys.path:
        sys.path.insert(0, jalur)

import app as webapp  # noqa: E402
from database import auth  # noqa: E402
from database.migrate import apply as apply_migrations  # noqa: E402

ADMIN_EMAIL = "admin@uji.local"
ADMIN_PASS = "sandi-admin-uji"
JWT_SECRET_UJI = "rahasia-uji"

ADMIN_ROUTES = (
    "/admin",
    "/admin/properti",
    "/admin/riwayat",
    "/admin/pengguna",
    "/admin/kualitas",
    "/admin/visualisasi",
    "/admin/model",
    "/admin/pengaturan",
)


class _TableParser(HTMLParser):
    """Ekstrak baris `<tbody>` seluruh tabel ber-class `data-table`."""

    def __init__(self):
        super().__init__()
        self.in_target_table = False
        self.table_depth = 0
        self.in_tbody = False
        self.in_row = False
        self.in_cell = False
        self.current_row = []
        self.current_cell = []
        self.current_table = []
        self.tables = []

    def handle_starttag(self, tag, attrs):
        attr_map = dict(attrs)
        if tag == "table":
            classes = (attr_map.get("class") or "").split()
            if not self.in_target_table and "data-table" in classes:
                self.in_target_table = True
                self.table_depth = 1
                self.current_table = []
                return
            if self.in_target_table:
                self.table_depth += 1
        if not self.in_target_table:
            return
        if tag == "tbody":
            self.in_tbody = True
        elif tag == "tr" and self.in_tbody:
            self.in_row = True
            self.current_row = []
        elif tag in ("td", "th") and self.in_row:
            self.in_cell = True
            self.current_cell = []

    def handle_endtag(self, tag):
        if not self.in_target_table:
            return
        if tag == "table":
            self.table_depth -= 1
            if self.table_depth == 0:
                self.in_target_table = False
                self.in_tbody = False
                self.tables.append(self.current_table)
        elif tag == "tbody":
            self.in_tbody = False
        elif tag == "tr" and self.in_row:
            self.in_row = False
            if self.current_row:
                self.current_table.append(self.current_row)
        elif tag in ("td", "th") and self.in_cell:
            self.in_cell = False
            teks = " ".join("".join(self.current_cell).split())
            self.current_row.append(teks)

    def handle_data(self, data):
        if self.in_cell:
            self.current_cell.append(data)


def parse_data_table_rows(html: str, table_index: int = 0) -> list[list[str]]:
    parser = _TableParser()
    parser.feed(html)
    if (
        not parser.tables
        or table_index >= len(parser.tables)
        or table_index < -len(parser.tables)
    ):
        return []
    return parser.tables[table_index]


@pytest.fixture
def client(tmp_path, monkeypatch):
    db = str(tmp_path / "admin_panel.db")
    apply_migrations(db, verbose=False)
    monkeypatch.setattr(webapp, "DB", db)
    monkeypatch.setenv("JWT_SECRET", JWT_SECRET_UJI)
    monkeypatch.setenv("ADMIN_EMAIL", ADMIN_EMAIL)
    monkeypatch.setenv("ADMIN_PASSWORD", ADMIN_PASS)
    # Registrasi wajib verifikasi email sejak commit sync. Jangan kirim SMTP
    # nyata dari pengujian panel; tangkap kodenya agar tes bisa verifikasi.
    terkirim = {}
    def kirim_palsu(email, kode, purpose):
        terkirim[email.lower()] = kode
    monkeypatch.setattr(webapp, "kirim_kode_email", kirim_palsu)
    con = auth.koneksi(db)
    auth.pastikan_admin(con)
    con.close()
    webapp.app.config.update(TESTING=True)
    client = webapp.app.test_client()
    client.kode_email = terkirim
    return client


def login_admin(client, email=ADMIN_EMAIL, password=ADMIN_PASS):
    return client.post(
        "/admin/login",
        data={"email": email, "password": password},
        follow_redirects=False,
    )


def ambil_csrf(client, path="/admin"):
    r = client.get(path)
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    m = re.search(r'<meta\s+name="csrf-token"\s+content="([^"]+)"', html)
    assert m is not None, f"Meta csrf-token tidak ditemukan di {path}"
    return m.group(1)


def tambah_properti_db(
    db_path: str,
    *,
    kota: str,
    harga: float,
    luas_m2: float = 100.0,
    luas_bangunan: float | None = 80.0,
    jumlah_kamar: int = 3,
    jumlah_kamar_mandi: int = 2,
    usia_bangunan: int = 5,
    kategori_harga: str | None = "Murah",
    sumber: str = "99.co",
) -> int:
    con = sqlite3.connect(db_path)
    con.row_factory = sqlite3.Row
    row = con.execute(
        "SELECT id, nama FROM cities WHERE nama = ? AND status = 'aktif'", (kota,)
    ).fetchone()
    assert row is not None, f"Kota uji {kota} tidak ditemukan di tabel cities"
    cur = con.execute(
        "INSERT INTO properti (sumber, lokasi, city_id, luas_m2, luas_bangunan,"
        " jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, harga, kategori_harga)"
        " VALUES (?,?,?,?,?,?,?,?,?,?)",
        (
            sumber,
            row["nama"],
            row["id"],
            luas_m2,
            luas_bangunan,
            jumlah_kamar,
            jumlah_kamar_mandi,
            usia_bangunan,
            harga,
            kategori_harga,
        ),
    )
    con.commit()
    pid = cur.lastrowid
    con.close()
    return pid


def tambah_history_db(
    db_path: str,
    *,
    user_id: int,
    lokasi: str,
    estimasi_harga: float,
    kategori_harga: str | None = "Murah",
    luas_m2: float = 100.0,
    luas_bangunan: float | None = 75.0,
    jumlah_kamar: int = 3,
    jumlah_kamar_mandi: int = 2,
    usia_bangunan: int = 0,
    confidence: float | None = 0.8,
    created_at: str = "2026-12-01 10:00:00",
    sumber: str = "prediksi",
    budget: float | None = None,
) -> int:
    con = sqlite3.connect(db_path)
    con.row_factory = sqlite3.Row
    row = con.execute(
        "SELECT id FROM cities WHERE nama = ? AND status = 'aktif'", (lokasi,)
    ).fetchone()
    cid = row["id"] if row else None
    cur = con.execute(
        "INSERT INTO history (user_id, city_id, lokasi, luas_m2, luas_bangunan,"
        " jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, estimasi_harga,"
        " rentang_bawah, rentang_atas, kategori_harga, confidence, created_at,"
        " sumber, budget)"
        " VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
        (
            user_id,
            cid,
            lokasi,
            luas_m2,
            luas_bangunan,
            jumlah_kamar,
            jumlah_kamar_mandi,
            usia_bangunan,
            estimasi_harga,
            estimasi_harga * 0.75,
            estimasi_harga * 1.25,
            kategori_harga,
            confidence,
            created_at,
            sumber,
            budget,
        ),
    )
    con.commit()
    hid = cur.lastrowid
    con.close()
    return hid


def daftar_user_api(client, username="ratna", email="ratna@example.com", password="sandi-kuat-88"):
    r = client.post(
        "/auth/register",
        json={"username": username, "email": email, "password": password},
    )
    assert r.status_code == 201
    kode = client.kode_email[email.lower()]
    verif = client.post("/auth/verify-email", json={"email": email, "kode": kode})
    assert verif.status_code == 200, verif.get_json()
    return verif.get_json()


def _parse_id_desimal(teks: str) -> float:
    bersih = teks.strip().replace(".", "").replace(",", ".")
    return float(bersih)


def unggah_impor_csv(client, csrf, isi, *, nama="data.csv", lewati=None, next_url="/admin/properti", ikuti=True):
    """POST multipart ke `/admin/properti/impor`; `isi` boleh str atau bytes."""
    if isinstance(isi, str):
        isi = isi.encode("utf-8")
    data = {
        "_csrf_token": csrf,
        "next": next_url,
        "file": (io.BytesIO(isi), nama),
    }
    if lewati is not None:
        data["lewati_duplikat"] = lewati
    return client.post(
        "/admin/properti/impor",
        data=data,
        content_type="multipart/form-data",
        follow_redirects=ikuti,
    )


# ------------------------------------------------------------------ 1. Akses & Guard


def test_semua_rute_admin_redirect_login_saat_belum_masuk(client):
    for rute in ADMIN_ROUTES:
        r = client.get(rute, follow_redirects=False)
        assert r.status_code == 302, f"Rute {rute} harus 302 tanpa sesi"
        assert urlparse(r.headers["Location"]).path == "/admin/login"

    for rute in (
        "/admin/properti/tambah",
        "/admin/properti/1/ubah",
        "/admin/properti/1/hapus",
        "/admin/properti/impor",
        "/admin/pengaturan/sandi",
    ):
        r = client.post(rute, follow_redirects=False)
        assert r.status_code == 302
        assert urlparse(r.headers["Location"]).path == "/admin/login"

    r_template = client.get("/admin/properti/template.csv", follow_redirects=False)
    assert r_template.status_code == 302
    assert urlparse(r_template.headers["Location"]).path == "/admin/login"


def test_halaman_login_standalone_dan_menolak_role_user(client):
    r = client.get("/admin/login")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "/static/css/admin.css" in html
    assert "/static/js/admin.js" in html
    assert "site.css" not in html
    assert "site.js" not in html

    daftar_user_api(client, username="budi", email="budi@example.com", password="sandi-user-99")
    tolak = client.post(
        "/admin/login",
        data={"email": "budi@example.com", "password": "sandi-user-99"},
        follow_redirects=False,
    )
    assert tolak.status_code == 401
    assert client.get("/admin", follow_redirects=False).status_code == 302


def test_semua_halaman_admin_setelah_login_header_csrf_dan_tanpa_bocor_rahasia(client):
    daftar_user_api(client, username="citra", email="citra@example.com", password="sandi-user-99")
    tambah_properti_db(webapp.DB, kota="Surabaya", harga=500_000_000, kategori_harga="Murah")

    r_login = login_admin(client)
    assert r_login.status_code == 302
    assert urlparse(r_login.headers["Location"]).path == "/admin"

    for rute in ADMIN_ROUTES:
        r = client.get(rute)
        assert r.status_code == 200, f"Gagal merender {rute}"
        assert r.headers.get("X-Content-Type-Options") == "nosniff"
        assert r.headers.get("X-Frame-Options") == "DENY"
        assert r.headers.get("Referrer-Policy") == "same-origin"

        html = r.get_data(as_text=True)
        assert "/static/css/admin.css" in html
        assert "site.css" not in html
        assert re.search(r'<meta\s+name="csrf-token"\s+content="[^"]{16,}"', html)
        for rahasia in (JWT_SECRET_UJI, ADMIN_PASS, "scrypt:", "pbkdf2:"):
            assert rahasia not in html, f"Teks sensitif {rahasia!r} bocor di {rute}"


# ------------------------------------------------------------------ 2. Dashboard


def test_dashboard_kpi_dan_render_history_kosong_maupun_terisi(client):
    u1 = daftar_user_api(client, username="adi", email="adi@example.com")
    u2 = daftar_user_api(client, username="bella", email="bella@example.com")
    con = auth.koneksi(webapp.DB)
    con.execute("UPDATE users SET is_active=0 WHERE id=?", (u2["user"]["id"],))
    auth.cabut_sesi(con, user_id=u2["user"]["id"])
    # Simulasikan sinyal perangkat berubah pada satu sesi aktif u1
    con.execute(
        "UPDATE refresh_tokens SET user_agent='HP-Lama', user_agent_terakhir='HP-Baru'"
        " WHERE user_id=? AND revoked_at IS NULL",
        (u1["user"]["id"],),
    )
    con.commit()
    con.close()

    tambah_properti_db(webapp.DB, kota="Surabaya", harga=400_000_000, kategori_harga="Murah", sumber="manual-web")
    tambah_properti_db(webapp.DB, kota="Surabaya", harga=900_000_000, kategori_harga="Mahal", sumber="99.co")
    tambah_properti_db(webapp.DB, kota="Bekasi", harga=350_000_000, kategori_harga="Murah", sumber="rumah123")
    tambah_properti_db(webapp.DB, kota="Bekasi", harga=750_000_000, kategori_harga="Mahal", sumber="rumah123")

    assert login_admin(client).status_code == 302

    # Fase A: history kosong
    r_kosong = client.get("/admin")
    assert r_kosong.status_code == 200
    html_kosong = r_kosong.get_data(as_text=True)
    assert "4" in html_kosong
    assert "1 manual-web &middot; 2 Murah / 2 Mahal" in html_kosong
    assert "2 aktif &middot; 1 nonaktif &middot; 1 admin" in html_kosong
    assert "0 pengguna unik &middot; 1 sesi aktif" in html_kosong
    assert "1 sinyal berubah" in html_kosong
    assert "Belum ada tren bulanan" in html_kosong
    assert "Belum ada riwayat prediksi" in html_kosong
    assert "Belum ada pencarian budget" in html_kosong
    assert '<svg\n          class="svg-column-chart"' not in html_kosong
    assert "svg-column-chart" not in html_kosong

    # Fase B: history terisi lintas bulan
    tambah_history_db(
        webapp.DB,
        user_id=u1["user"]["id"],
        lokasi="Surabaya",
        estimasi_harga=620_000_000,
        kategori_harga="Murah",
        created_at="2026-11-10 08:00:00",
    )
    tambah_history_db(
        webapp.DB,
        user_id=u2["user"]["id"],
        lokasi="Bekasi",
        estimasi_harga=810_000_000,
        kategori_harga="Mahal",
        created_at="2026-12-01 09:30:00",
    )
    tambah_history_db(
        webapp.DB,
        user_id=u1["user"]["id"],
        lokasi="Surabaya",
        estimasi_harga=700_000_000,
        kategori_harga="Mahal",
        created_at="2026-12-05 14:15:00",
    )

    r_isi = client.get("/admin")
    assert r_isi.status_code == 200
    html_isi = r_isi.get_data(as_text=True)
    assert "2 pengguna unik &middot; 1 sesi aktif" in html_isi
    assert 'class="svg-column-chart"' in html_isi
    assert "<svg" in html_isi
    assert "Nov 26" in html_isi
    assert "Des 26" in html_isi
    assert "adi@example.com" in html_isi
    assert "bella@example.com" in html_isi
    assert "Belum ada riwayat prediksi" not in html_isi


# ------------------------------------------------------------------ 3. Kualitas Data


def test_kualitas_data_kosong_bucket_dan_daftar_wilayah_tipis(client):
    assert login_admin(client).status_code == 302

    r_kosong = client.get("/admin/kualitas")
    assert r_kosong.status_code == 200
    assert "Belum ada data untuk diukur" in r_kosong.get_data(as_text=True)

    for i in range(105):
        tambah_properti_db(
            webapp.DB,
            kota="Surabaya",
            harga=400_000_000 + i * 1_000_000,
            kategori_harga="Murah" if i < 52 else "Mahal",
        )
    for i in range(5):
        tambah_properti_db(
            webapp.DB,
            kota="Bekasi",
            harga=350_000_000 + i * 10_000_000,
            kategori_harga="Murah",
            luas_bangunan=None if i == 0 else 80.0,
        )

    r = client.get("/admin/kualitas")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "1 wilayah tipis" in html

    rows = parse_data_table_rows(html)
    assert len(rows) == 1
    assert rows[0][0] == "Bekasi"
    assert rows[0][1] == "5"
    assert rows[0][2] == "95"


# ------------------------------------------------------------------ 4. Data Properti


def test_properti_filter_dan_paginasi_serta_clamping(client):
    ids_sby = []
    for i in range(18):
        pid = tambah_properti_db(
            webapp.DB,
            kota="Surabaya",
            harga=400_000_000 + i * 20_000_000,
            kategori_harga="Murah" if i < 9 else "Mahal",
            sumber="manual-web" if i < 4 else "99.co",
        )
        ids_sby.append(pid)
    for i in range(12):
        tambah_properti_db(
            webapp.DB,
            kota="Bekasi",
            harga=350_000_000 + i * 25_000_000,
            kategori_harga="Murah" if i < 6 else "Mahal",
            sumber="rumah123",
        )

    assert login_admin(client).status_code == 302

    # Halaman 1 default (25 dari 30)
    r1 = client.get("/admin/properti")
    assert r1.status_code == 200
    html1 = r1.get_data(as_text=True)
    assert "Menampilkan 1&ndash;25 dari 30 data" in html1
    assert "(Halaman 1 / 2)" in html1
    assert len(parse_data_table_rows(html1)) == 25

    # Halaman 2 & clamping page di luar batas atas/bawah
    r2 = client.get("/admin/properti?page=2")
    html2 = r2.get_data(as_text=True)
    assert "Menampilkan 26&ndash;30 dari 30 data" in html2
    assert "(Halaman 2 / 2)" in html2
    assert len(parse_data_table_rows(html2)) == 5

    r_high = client.get("/admin/properti?page=999")
    assert r_high.status_code == 200
    assert "Menampilkan 26&ndash;30 dari 30 data" in r_high.get_data(as_text=True)

    r_low = client.get("/admin/properti?page=-5")
    assert r_low.status_code == 200
    assert "Menampilkan 1&ndash;25 dari 30 data" in r_low.get_data(as_text=True)

    # Pencarian per kolom (substring, tidak peka huruf besar/kecil)
    rows_q = parse_data_table_rows(
        client.get("/admin/properti?q=sura&kolom=lokasi").get_data(as_text=True)
    )
    assert len(rows_q) == 18
    assert all("Surabaya" in row[1] for row in rows_q)

    target_id = ids_sby[5]
    rows_qid = parse_data_table_rows(
        client.get(f"/admin/properti?q={target_id}&kolom=id").get_data(as_text=True)
    )
    # Pencarian ID bersifat substring: target harus ada di hasil
    assert f"#{target_id}" in [r[0] for r in rows_qid]

    # Wildcard LIKE aman: `%` tidak diperlakukan sebagai wildcard
    r_like = client.get("/admin/properti?q=%25&kolom=lokasi")
    assert r_like.status_code == 200
    assert len(parse_data_table_rows(r_like.get_data(as_text=True))) == 0

    # Pencarian kolom kategori & sumber
    rows_kat = parse_data_table_rows(
        client.get("/admin/properti?q=murah&kolom=kategori").get_data(as_text=True)
    )
    assert len(rows_kat) == 15 and all(r[7] == "Murah" for r in rows_kat)

    rows_manual = parse_data_table_rows(
        client.get("/admin/properti?q=manual&kolom=sumber").get_data(as_text=True)
    )
    assert len(rows_manual) == 4 and all(r[8] == "manual-web" for r in rows_manual)

    # Sortir: ID naik (1..30) lalu ID turun (30..1)
    r_asc = client.get("/admin/properti?sort=id&arah=asc&per_page=50")
    rows_asc = parse_data_table_rows(r_asc.get_data(as_text=True))
    assert len(rows_asc) == 30
    assert rows_asc[0][0] == f"#{ids_sby[0]}" and rows_asc[-1][0] == f"#{rows_asc[1][0].replace('#', '')}"
    ids_asc = [_parse_id_desimal(r[0].lstrip("#")) for r in rows_asc]
    assert ids_asc == sorted(ids_asc)

    r_desc = client.get("/admin/properti?sort=id&arah=desc&per_page=50")
    ids_desc = [_parse_id_desimal(r[0].lstrip("#")) for r in parse_data_table_rows(r_desc.get_data(as_text=True))]
    assert ids_desc == sorted(ids_desc, reverse=True)

    # Sortir: lokasi A-Z lalu Z-A
    r_lok_asc = client.get("/admin/properti?sort=lokasi&arah=asc&per_page=50")
    lok_asc = [r[1] for r in parse_data_table_rows(r_lok_asc.get_data(as_text=True))]
    assert lok_asc == sorted(lok_asc)

    r_lok_desc = client.get("/admin/properti?sort=lokasi&arah=desc&per_page=50")
    lok_desc = [r[1] for r in parse_data_table_rows(r_lok_desc.get_data(as_text=True))]
    assert lok_desc == sorted(lok_desc, reverse=True)

    # Sortir harga: naik lalu turun
    r_h_asc = client.get("/admin/properti?sort=harga&arah=asc&per_page=50")
    h_asc = [_parse_id_desimal(r[6].replace("Rp", "").replace(".", "").split(",")[0]) for r in parse_data_table_rows(r_h_asc.get_data(as_text=True))]
    assert h_asc == sorted(h_asc)

    r_h_desc = client.get("/admin/properti?sort=harga&arah=desc&per_page=50")
    h_desc = [_parse_id_desimal(r[6].replace("Rp", "").replace(".", "").split(",")[0]) for r in parse_data_table_rows(r_h_desc.get_data(as_text=True))]
    assert h_desc == sorted(h_desc, reverse=True)

    # Urut default ID turun bila arah hilang; nilai kolom tidak dikenal diabaikan
    r_buruk = client.get("/admin/properti?sort=kota&arah=sideways")
    assert r_buruk.status_code == 200
    assert "Menampilkan 1&ndash;25 dari 30 data" in r_buruk.get_data(as_text=True)


def test_properti_pencarian_budget_toleransi_dan_input_invalid(client):
    """Pencarian budget lama dihapus; diganti cari per kolom numerik + sortir harga."""
    harga_daftar = [
        300_000_000,
        420_000_000,
        480_000_000,
        500_000_000,
        530_000_000,
        590_000_000,
        750_000_000,
    ]
    id_ke_harga = {}
    for h in harga_daftar:
        pid = tambah_properti_db(webapp.DB, kota="Surabaya", harga=h, kategori_harga="Murah")
        id_ke_harga[f"#{pid}"] = h

    assert login_admin(client).status_code == 302

    # Pencarian substring pada kolom harga (mis. "750" -> 1 baris)
    r_h = client.get("/admin/properti?q=750&kolom=harga")
    assert r_h.status_code == 200
    rows_h = parse_data_table_rows(r_h.get_data(as_text=True))
    assert len(rows_h) == 1 and id_ke_harga[rows_h[0][0]] == 750_000_000

    # Pencarian substring pada kolom LT (mis. "100" -> luas_m2=100 semua)
    rows_lt = parse_data_table_rows(
        client.get("/admin/properti?q=100&kolom=lt").get_data(as_text=True)
    )
    assert len(rows_lt) == 7 and all(r[2].startswith("100") for r in rows_lt)

    # Sortir harga naik/turun
    r_asc = client.get("/admin/properti?sort=harga&arah=asc")
    urut_asc = [id_ke_harga[row[0]] for row in parse_data_table_rows(r_asc.get_data(as_text=True))]
    assert urut_asc == sorted(harga_daftar)

    r_desc = client.get("/admin/properti?sort=harga&arah=desc")
    urut_desc = [id_ke_harga[row[0]] for row in parse_data_table_rows(r_desc.get_data(as_text=True))]
    assert urut_desc == sorted(harga_daftar, reverse=True)

    # Kolom tidak dikenal diabaikan -> daftar penuh tanpa error
    r_buruk = client.get("/admin/properti?sort=budget&kolom=budget&q=abc")
    assert r_buruk.status_code == 200
    assert "Selisih Budget" not in r_buruk.get_data(as_text=True)


def test_properti_crud_csrf_validasi_dan_anti_open_redirect(client):
    tambah_properti_db(webapp.DB, kota="Surabaya", harga=300_000_000, kategori_harga="Murah")
    pid_mid = tambah_properti_db(webapp.DB, kota="Surabaya", harga=500_000_000, kategori_harga="Mahal")
    tambah_properti_db(webapp.DB, kota="Surabaya", harga=700_000_000, kategori_harga="Mahal")

    assert login_admin(client).status_code == 302
    csrf = ambil_csrf(client, "/admin/properti")

    # Tanpa CSRF -> 403
    assert client.post("/admin/properti/tambah", data={"lokasi": "Surabaya"}).status_code == 403
    assert client.post(f"/admin/properti/{pid_mid}/ubah", data={"lokasi": "Surabaya"}).status_code == 403
    assert client.post(f"/admin/properti/{pid_mid}/hapus", data={}).status_code == 403

    # Tambah sukses (auto kategori dari median Surabaya = 500 jt -> 800 jt jadi Mahal, sumber manual-web)
    r_add = client.post(
        "/admin/properti/tambah",
        data={
            "_csrf_token": csrf,
            "next": "https://evil.example/phish",
            "lokasi": "Surabaya",
            "luas_m2": "150",
            "luas_bangunan": "0",
            "jumlah_kamar": "3",
            "jumlah_kamar_mandi": "2",
            "usia_bangunan": "4",
            "harga": "800000000",
            "kategori_harga": "",
        },
        follow_redirects=False,
    )
    assert r_add.status_code == 302
    parsed_loc = urlparse(r_add.headers["Location"])
    assert parsed_loc.netloc == "" and parsed_loc.path == "/admin/properti"

    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    baru = con.execute("SELECT * FROM properti ORDER BY id DESC LIMIT 1").fetchone()
    total_sekarang = con.execute("SELECT COUNT(*) FROM properti").fetchone()[0]
    con.close()
    assert total_sekarang == 4
    assert baru["sumber"] == "manual-web"
    assert baru["lokasi"] == "Surabaya"
    assert baru["luas_bangunan"] is None
    assert baru["kategori_harga"] == "Mahal"

    # Input invalid & kota tidak didukung tidak pernah 500 dan tidak menambah baris
    kasus_invalid = [
        {"lokasi": "Surabaya", "luas_m2": "bukan-angka", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
        {"lokasi": "Surabaya", "luas_m2": "120", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "-1000"},
        {"lokasi": "Surabaya", "luas_m2": "9.9", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
        {"lokasi": "Surabaya", "luas_m2": "100", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "10000000001"},
        {"lokasi": "Surabaya", "luas_m2": "120", "jumlah_kamar": "51", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
        {"lokasi": "Surabaya", "luas_m2": "120", "luas_bangunan": "100001", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
        {"lokasi": "Kota Fiktif", "luas_m2": "120", "jumlah_kamar": "3", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
        {"lokasi": "Surabaya", "luas_m2": "120", "jumlah_kamar": "2.5", "jumlah_kamar_mandi": "2", "usia_bangunan": "5", "harga": "400000000"},
    ]
    for payload_bad in kasus_invalid:
        rb = client.post(
            "/admin/properti/tambah",
            data={"_csrf_token": csrf, **payload_bad},
            follow_redirects=True,
        )
        assert rb.status_code == 200
        assert "alert--danger" in rb.get_data(as_text=True)

    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 4
    con.close()

    # Ubah: perbarui luas_bangunan & turunkan harga jadi 200 jt -> kategori otomatis dihitung ulang jadi Murah
    r_edit = client.post(
        f"/admin/properti/{baru['id']}/ubah",
        data={
            "_csrf_token": csrf,
            "next": "//evil.example/hack",
            "lokasi": "Surabaya",
            "luas_m2": "150",
            "luas_bangunan": "185.5",
            "jumlah_kamar": "4",
            "jumlah_kamar_mandi": "3",
            "usia_bangunan": "2",
            "harga": "200000000",
            "kategori_harga": "",
        },
        follow_redirects=False,
    )
    assert r_edit.status_code == 302
    assert urlparse(r_edit.headers["Location"]).netloc == ""
    assert urlparse(r_edit.headers["Location"]).path == "/admin/properti"

    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    diubah = con.execute("SELECT * FROM properti WHERE id = ?", (baru["id"],)).fetchone()
    con.close()
    assert diubah["luas_bangunan"] == 185.5
    assert diubah["harga"] == 200_000_000.0
    assert diubah["kategori_harga"] == "Murah"

    # Hapus valid + uji next internal aman dipertahankan tanpa `aksi`
    r_del = client.post(
        f"/admin/properti/{baru['id']}/hapus",
        data={"_csrf_token": csrf, "next": "/admin/properti?kota=Surabaya&aksi=tambah"},
        follow_redirects=False,
    )
    assert r_del.status_code == 302
    assert r_del.headers["Location"].endswith("/admin/properti?kota=Surabaya")

    # Hapus ID tidak ada + anti open-redirect -> aman tanpa 500
    r_del_miss = client.post(
        "/admin/properti/999999/hapus",
        data={"_csrf_token": csrf, "next": "https://evil.example"},
        follow_redirects=False,
    )
    assert r_del_miss.status_code == 302
    assert urlparse(r_del_miss.headers["Location"]).path == "/admin/properti"
    assert urlparse(r_del_miss.headers["Location"]).netloc == ""
    assert "tidak ditemukan" in client.get("/admin/properti").get_data(as_text=True)


# ------------------------------------------------------------------ 4. Riwayat & Pengguna


def test_riwayat_empty_state_filter_tanggal_dan_paginasi(client):
    assert login_admin(client).status_code == 302

    r_kosong = client.get("/admin/riwayat")
    assert r_kosong.status_code == 200
    assert "Belum ada riwayat prediksi" in r_kosong.get_data(as_text=True)

    u_budi = daftar_user_api(client, username="budi", email="budi@example.com")
    u_citra = daftar_user_api(client, username="citra", email="citra@example.com")

    # 10 baris di Oktober (Bekasi, Murah, budi), 10 di November (Depok, Mahal, citra), 8 di Desember (Surabaya, Murah, budi)
    for i in range(10):
        tambah_history_db(
            webapp.DB,
            user_id=u_budi["user"]["id"],
            lokasi="Bekasi",
            estimasi_harga=400_000_000 + i * 1_000_000,
            kategori_harga="Murah",
            created_at=f"2026-10-{10 + i:02d} 10:00:00",
        )
    for i in range(10):
        tambah_history_db(
            webapp.DB,
            user_id=u_citra["user"]["id"],
            lokasi="Depok",
            estimasi_harga=950_000_000 + i * 1_000_000,
            kategori_harga="Mahal",
            created_at=f"2026-11-{10 + i:02d} 12:00:00",
        )
    for i in range(8):
        tambah_history_db(
            webapp.DB,
            user_id=u_budi["user"]["id"],
            lokasi="Surabaya",
            estimasi_harga=500_000_000 + i * 1_000_000,
            kategori_harga="Murah",
            created_at=f"2026-12-{1 + i:02d} 15:00:00",
        )

    # Paginasi: 28 baris total -> halaman 1 = 25, halaman 2 = 3
    r1 = client.get("/admin/riwayat")
    assert r1.status_code == 200
    assert "Menampilkan 1&ndash;25 dari 28 riwayat" in r1.get_data(as_text=True)
    assert len(parse_data_table_rows(r1.get_data(as_text=True))) == 25

    r2 = client.get("/admin/riwayat?page=2")
    assert "Menampilkan 26&ndash;28 dari 28 riwayat" in r2.get_data(as_text=True)
    assert len(parse_data_table_rows(r2.get_data(as_text=True))) == 3

    # Pencarian per kolom (substring, case-insensitive)
    rows_q = parse_data_table_rows(
        client.get("/admin/riwayat?q=citra&kolom=pengguna").get_data(as_text=True)
    )
    assert len(rows_q) == 10 and all("citra" in row[2].lower() for row in rows_q)

    rows_kota = parse_data_table_rows(
        client.get("/admin/riwayat?q=depok&kolom=lokasi").get_data(as_text=True)
    )
    assert len(rows_kota) == 10 and all("Depok" in row[3] for row in rows_kota)

    rows_kat = parse_data_table_rows(
        client.get("/admin/riwayat?q=murah&kolom=kategori&per_page=50").get_data(as_text=True)
    )
    assert len(rows_kat) == 18 and all(row[6] == "Murah" for row in rows_kat)

    # Parameter filter lama tidak lagi dipakai: diabaikan, bukan error
    r_lama = client.get("/admin/riwayat?kota=Depok&kategori=Mahal&dari=2026-11-01&sampai=2026-11-30")
    assert r_lama.status_code == 200
    assert "Menampilkan 1&ndash;25 dari 28 riwayat" in r_lama.get_data(as_text=True)


def test_riwayat_filter_jenis_prediksi_dan_budget(client):
    assert login_admin(client).status_code == 302
    u_budi = daftar_user_api(client, username="budi", email="budi@example.com")

    tambah_history_db(
        webapp.DB, user_id=u_budi["user"]["id"], lokasi="Bekasi",
        estimasi_harga=400_000_000,
    )
    tambah_history_db(
        webapp.DB, user_id=u_budi["user"]["id"], lokasi="Bekasi",
        estimasi_harga=480_000_000, sumber="budget", budget=500_000_000,
    )

    # Halaman default (Riwayat Prediksi) hanya memuat sumber prediksi
    html = client.get("/admin/riwayat").get_data(as_text=True)
    assert len(parse_data_table_rows(html)) == 1
    assert html.count('>Dari budget</span>') == 0
    assert "Budget Rp 500,00 jt" not in html

    # Halaman budget (menu terpisah) hanya memuat sumber budget
    rows_budget = parse_data_table_rows(
        client.get("/admin/riwayat?jenis=budget").get_data(as_text=True)
    )
    assert len(rows_budget) == 1 and "Dari budget" in rows_budget[0][3]
    html_budget = client.get("/admin/riwayat?jenis=budget").get_data(as_text=True)
    assert ">Budget<" in html_budget and "Rp 500.000.000" in html_budget
    assert "Properti Rekomendasi" in html_budget
    assert "cell-sub\">Budget Rp" not in html_budget

    # Nilai jenis tidak dikenal dianggap prediksi (bukan error)
    r_salah = client.get("/admin/riwayat?jenis=kamera")
    assert r_salah.status_code == 200
    assert len(parse_data_table_rows(r_salah.get_data(as_text=True))) == 1


def test_pengguna_filter_badge_dan_aksi_api_dengan_csrf(client):
    u_budi = daftar_user_api(client, username="budi", email="budi@example.com", password="sandi-budi-88")
    daftar_user_api(client, username="citra", email="citra@example.com", password="sandi-citra-88")
    budi_id = u_budi["user"]["id"]

    assert login_admin(client).status_code == 302
    r_list = client.get("/admin/pengguna")
    assert r_list.status_code == 200
    html = r_list.get_data(as_text=True)
    assert "Akun Anda" in html
    assert "Tidak dapat menonaktifkan akun sendiri" in html
    assert "budi@example.com" in html and "citra@example.com" in html

    # Pencarian per kolom (substring, case-insensitive)
    rows_q = parse_data_table_rows(
        client.get("/admin/pengguna?q=budi&kolom=pengguna").get_data(as_text=True)
    )
    assert len(rows_q) == 1 and "budi" in rows_q[0][1]

    rows_admin = parse_data_table_rows(
        client.get("/admin/pengguna?q=admin&kolom=role").get_data(as_text=True)
    )
    assert len(rows_admin) == 1 and ADMIN_EMAIL in rows_admin[0][1]

    rows_user = parse_data_table_rows(
        client.get("/admin/pengguna?q=user&kolom=role").get_data(as_text=True)
    )
    assert len(rows_user) == 2

    rows_aktif = parse_data_table_rows(
        client.get("/admin/pengguna?q=aktif&kolom=status").get_data(as_text=True)
    )
    assert len(rows_aktif) == 3

    # Parameter filter lama diabaikan, bukan error
    r_lama = client.get("/admin/pengguna?role=user&status=nonaktif")
    assert r_lama.status_code == 200
    assert "Menampilkan 1&ndash;3 dari 3 akun" in r_lama.get_data(as_text=True)

    csrf = ambil_csrf(client, "/admin/pengguna")

    # Tanpa X-CSRF-Token -> 403
    assert client.patch(f"/api/users/{budi_id}", json={"is_active": False}).status_code == 403
    assert client.post(f"/api/users/{budi_id}/reset-password").status_code == 403

    # Nonaktifkan user dengan X-CSRF-Token valid -> 200 dan langsung memblokir token & login
    r_deact = client.patch(
        f"/api/users/{budi_id}",
        json={"is_active": False},
        headers={"X-CSRF-Token": csrf},
    )
    assert r_deact.status_code == 200 and r_deact.get_json()["is_active"] is False

    rows_nonaktif = parse_data_table_rows(client.get("/admin/pengguna?q=nonaktif&kolom=status").get_data(as_text=True))
    assert len(rows_nonaktif) == 1 and "budi" in rows_nonaktif[0][1]

    assert client.get(
        "/history", headers={"Authorization": f"Bearer {u_budi['access_token']}"}
    ).status_code == 401
    assert client.post("/auth/refresh", json={"refresh_token": u_budi["refresh_token"]}).status_code == 401
    assert client.post(
        "/auth/login", json={"email": "budi@example.com", "password": "sandi-budi-88"}
    ).status_code == 403

    # Aktifkan kembali -> login baru -> reset sandi oleh admin via X-CSRF-Token
    assert client.patch(
        f"/api/users/{budi_id}",
        json={"is_active": True},
        headers={"X-CSRF-Token": csrf},
    ).status_code == 200
    sesi_budi = client.post(
        "/auth/login", json={"email": "budi@example.com", "password": "sandi-budi-88"}
    )
    assert sesi_budi.status_code == 200
    refresh_budi = sesi_budi.get_json()["refresh_token"]

    r_reset = client.post(
        f"/api/users/{budi_id}/reset-password",
        headers={"X-CSRF-Token": csrf},
    )
    assert r_reset.status_code == 200
    sandi_sementara = r_reset.get_json()["password_sementara"]
    assert len(sandi_sementara) >= 8

    # Sesi lama dicabut, sandi lama ditolak, sandi sementara diterima
    assert client.post("/auth/refresh", json={"refresh_token": refresh_budi}).status_code == 401
    assert client.post(
        "/auth/login", json={"email": "budi@example.com", "password": "sandi-budi-88"}
    ).status_code == 401
    assert client.post(
        "/auth/login", json={"email": "budi@example.com", "password": sandi_sementara}
    ).status_code == 200


# ------------------------------------------------------------------ 5. Model & Pengaturan


def test_visualisasi_dinamis_dan_tetap_aman_saat_kosong(client, tmp_path, monkeypatch):
    """Halaman visualisasi menghitung ulang grafik tiap render (bukan gambar statis)."""
    assert login_admin(client).status_code == 302

    # Kondisi kosong: belum ada properti/riwayat, halaman tetap 200.
    r = client.get("/admin/visualisasi")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "Alur data" in html
    assert "Belum ada data properti" in html
    assert "Status akun" in html

    # Tambah properti: komposisi kategori langsung berubah tanpa restart.
    tambah_properti_db(webapp.DB, kota="Surabaya", harga=500_000_000, kategori_harga="Murah")
    tambah_properti_db(
        webapp.DB, kota="Surabaya", harga=620_000_000, kategori_harga="Murah",
        sumber="manual-web",
    )
    tambah_properti_db(
        webapp.DB, kota="Bandung", harga=900_000_000, kategori_harga="Mahal",
        luas_bangunan=None, sumber="impor-csv",
    )
    html2 = client.get("/admin/visualisasi").get_data(as_text=True)
    assert 'aria-label="Dataset: 2 Murah, 1 Mahal"' in html2
    assert "2 Murah" in html2 and "manual-web" in html2

    tambah_properti_db(webapp.DB, kota="Bandung", harga=850_000_000, kategori_harga="Murah")
    html3 = client.get("/admin/visualisasi").get_data(as_text=True)
    assert 'aria-label="Dataset: 3 Murah, 1 Mahal"' in html3

    # Riwayat: donut jenis perhitungan ikut berubah saat baris baru disimpan.
    con = sqlite3.connect(webapp.DB)
    admin_id = con.execute("SELECT id FROM users WHERE role='admin'").fetchone()[0]
    con.close()
    tambah_history_db(
        webapp.DB, user_id=admin_id, lokasi="Surabaya",
        estimasi_harga=520_000_000, sumber="prediksi",
    )
    tambah_history_db(
        webapp.DB, user_id=admin_id, lokasi="Surabaya",
        estimasi_harga=480_000_000, sumber="budget", budget=500_000_000,
    )
    html4 = client.get("/admin/visualisasi").get_data(as_text=True)
    assert "Riwayat: 50.0% cek harga, 50.0% dari budget" in html4
    assert "1 cek harga" in html4 and "1 dari budget" in html4

    tambah_history_db(
        webapp.DB, user_id=admin_id, lokasi="Bandung",
        estimasi_harga=700_000_000, sumber="prediksi",
    )
    html5 = client.get("/admin/visualisasi").get_data(as_text=True)
    assert "Riwayat: 66.7% cek harga" in html5

    # Metrik model nyata ikut tampil (dari ml/metrics.json).
    assert "0,5138" in html5 and "Klasifikasi Murah/Mahal" in html5

    # Tanpa dokumentasi.json dan metrics.json: fallback tetap dirender 200.
    root_kosong = tmp_path / "root_visualisasi_kosong"
    root_kosong.mkdir()
    monkeypatch.setitem(webapp.ADMIN_DEPS, "ROOT", str(root_kosong))
    monkeypatch.setitem(webapp.ADMIN_DEPS, "load_dokumentasi", lambda: None)
    html6 = client.get("/admin/visualisasi").get_data(as_text=True)
    assert "Dokumentasi belum ada" in html6
    assert "Jalankan python ml/laporan.py" in html6
    assert "Metrik regresi belum tersedia" in html6


def test_model_metrik_filter_sorting_dan_graceful_fallback(client, tmp_path, monkeypatch):
    assert login_admin(client).status_code == 302

    # Baca metrik nyata dari ml/metrics.json
    r = client.get("/admin/model")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "0,5138" in html
    assert "86,59%" in html
    assert "Matriks Konfusi" in html

    # Filter q (default kolom kota) & kolom lain
    r_q = client.get("/admin/model?q=Surabaya")
    rows_q = parse_data_table_rows(r_q.get_data(as_text=True), table_index=1)
    assert len(rows_q) == 1 and rows_q[0][0] == "Surabaya"

    r_q_mae = client.get("/admin/model?q=624&kolom=mae")
    assert r_q_mae.status_code == 200
    rows_q_mae = parse_data_table_rows(r_q_mae.get_data(as_text=True), table_index=1)
    # MAE tampil terformat ("Rp 6,24 M ..."); filter memakai nilai mentahnya
    assert len(rows_q_mae) == 1 and "6.240.940.301" in rows_q_mae[0][2]

    # Sorting n naik (default turun), lalu r2 naik
    r_sort = client.get("/admin/model?sort=n&arah=asc")
    assert r_sort.status_code == 200
    rows_sort = parse_data_table_rows(r_sort.get_data(as_text=True), table_index=1)
    daftar_n = [_parse_id_desimal(row[1]) for row in rows_sort]
    assert len(daftar_n) >= 2
    assert daftar_n == sorted(daftar_n)

    r_r2 = client.get("/admin/model?sort=r2&arah=asc")
    rows_r2 = parse_data_table_rows(r_r2.get_data(as_text=True), table_index=1)
    daftar_r2 = [_parse_id_desimal(row[3]) for row in rows_r2]
    assert len(daftar_r2) >= 2
    assert daftar_r2 == sorted(daftar_r2)

    # Parameter filter lama (filter/urut) diabaikan, bukan error
    r_lama = client.get("/admin/model?filter=aman&urut=n_desc")
    assert r_lama.status_code == 200
    assert "Menampilkan 1&ndash;25 dari" in r_lama.get_data(as_text=True)

    # Graceful fallback saat metrics.json hilang dan load_dokumentasi -> None
    root_kosong = tmp_path / "root_kosong"
    root_kosong.mkdir()
    monkeypatch.setitem(webapp.ADMIN_DEPS, "ROOT", str(root_kosong))
    monkeypatch.setitem(webapp.ADMIN_DEPS, "load_dokumentasi", lambda: None)

    r_hilang = client.get("/admin/model")
    assert r_hilang.status_code == 200
    html_hilang = r_hilang.get_data(as_text=True)
    assert "Dokumentasi model belum ditemukan" in html_hilang
    assert "ml/metrics.json" in html_hilang

    # Graceful fallback saat metrics.json rusak (corrupt JSON)
    (root_kosong / "ml").mkdir()
    (root_kosong / "ml" / "metrics.json").write_text("{bukan-json-valid", encoding="utf-8")
    r_rusak = client.get("/admin/model")
    assert r_rusak.status_code == 200
    assert "Data evaluasi kota belum tersedia" in r_rusak.get_data(as_text=True)

    # Partial metrics.json (mis. hanya regression_by_city) tetap aman 200 tanpa UndefinedError
    # sekaligus memastikan kota n >= 100 dengan R2 < 0 tidak dihitung ke kota_aman.
    (root_kosong / "ml" / "metrics.json").write_text(
        '{"regression_by_city": {"Surabaya": {"n": 120, "mae_rupiah": 300000000, "r2": 0.65},'
        ' "Depok": {"n": 150, "mae_rupiah": 450000000, "r2": -0.25}}}',
        encoding="utf-8",
    )
    r_parsial = client.get("/admin/model")
    assert r_parsial.status_code == 200
    html_parsial = r_parsial.get_data(as_text=True)
    assert "1 kota n &ge; 100 &middot; 1 kota R&sup2; &lt; 0" in html_parsial
    rows_parsial = parse_data_table_rows(html_parsial, table_index=-1)
    assert len(rows_parsial) == 2 and len(rows_parsial[0]) == 5
    rows_parsial_aman = parse_data_table_rows(
        client.get("/admin/model?q=Surabaya&kolom=kota").get_data(as_text=True), table_index=-1
    )
    assert len(rows_parsial_aman) == 1 and rows_parsial_aman[0][0] == "Surabaya"


def test_pencarian_angka_ekstrem_dan_unicode_tidak_pernah_500(client):
    assert login_admin(client).status_code == 302
    for rute in ("/admin/properti", "/admin/riwayat", "/admin/pengguna"):
        for q_aneh in ("99999999999999999999999999", "%C2%B2"):
            r = client.get(f"{rute}?q={q_aneh}")
            assert r.status_code == 200, f"{rute}?q={q_aneh} memicu {r.status_code}"


def test_pengaturan_dan_ganti_sandi_cabut_sesi_dan_blokir_sandi_lama(client):
    sesi_api_admin = client.post(
        "/auth/login", json={"email": ADMIN_EMAIL, "password": ADMIN_PASS}
    )
    assert sesi_api_admin.status_code == 200
    refresh_admin_lama = sesi_api_admin.get_json()["refresh_token"]

    assert login_admin(client).status_code == 302
    r_view = client.get("/admin/pengaturan")
    assert r_view.status_code == 200
    html_view = r_view.get_data(as_text=True)
    assert ADMIN_EMAIL in html_view
    assert "Cookie HttpOnly" in html_view
    assert "Rate-Limit Login DB" in html_view

    csrf = ambil_csrf(client, "/admin/pengaturan")

    # Tanpa CSRF -> 403
    assert client.post(
        "/admin/pengaturan/sandi",
        data={
            "sandi_lama": ADMIN_PASS,
            "sandi_baru": "sandi-baru-aman-99",
            "konfirmasi_sandi": "sandi-baru-aman-99",
        },
    ).status_code == 403

    # Validasi penolakan kasus salah
    kasus_ditolak = [
        ({"sandi_lama": "", "sandi_baru": "sandi-baru-aman-99", "konfirmasi_sandi": "sandi-baru-aman-99"}, "wajib diisi"),
        ({"sandi_lama": "sandi-lama-keliru", "sandi_baru": "sandi-baru-aman-99", "konfirmasi_sandi": "sandi-baru-aman-99"}, "tidak sesuai"),
        ({"sandi_lama": ADMIN_PASS, "sandi_baru": "sandi-baru-aman-99", "konfirmasi_sandi": "beda-konfirmasi"}, "tidak cocok"),
        ({"sandi_lama": ADMIN_PASS, "sandi_baru": ADMIN_PASS, "konfirmasi_sandi": ADMIN_PASS}, "tidak boleh sama"),
        ({"sandi_lama": ADMIN_PASS, "sandi_baru": "pendek1", "konfirmasi_sandi": "pendek1"}, "minimal 8 karakter"),
    ]
    for data_form, pesan_diharap in kasus_ditolak:
        r_tolak = client.post(
            "/admin/pengaturan/sandi",
            data={"_csrf_token": csrf, **data_form},
            follow_redirects=True,
        )
        assert r_tolak.status_code == 200
        assert pesan_diharap in r_tolak.get_data(as_text=True)

    # Refresh token admin masih valid sebelum ganti sandi sukses
    sandi_baru = "sandi-baru-aman-99"
    r_ok = client.post(
        "/admin/pengaturan/sandi",
        data={
            "_csrf_token": csrf,
            "sandi_lama": ADMIN_PASS,
            "sandi_baru": sandi_baru,
            "konfirmasi_sandi": sandi_baru,
        },
        follow_redirects=False,
    )
    assert r_ok.status_code == 302
    assert urlparse(r_ok.headers["Location"]).path == "/admin/pengaturan"
    assert "berhasil diperbarui" in client.get("/admin/pengaturan").get_data(as_text=True)

    # Refresh token lama dicabut (401)
    assert client.post("/auth/refresh", json={"refresh_token": refresh_admin_lama}).status_code == 401

    # Keluar lalu uji login sandi lama (401) vs sandi baru (302)
    assert client.get("/admin/logout").status_code == 302
    assert login_admin(client, password=ADMIN_PASS).status_code == 401
    assert client.post(
        "/auth/login", json={"email": ADMIN_EMAIL, "password": ADMIN_PASS}
    ).status_code == 401

    r_login_baru = login_admin(client, password=sandi_baru)
    assert r_login_baru.status_code == 302
    assert urlparse(r_login_baru.headers["Location"]).path == "/admin"
    assert client.get("/admin").status_code == 200


def test_csrf_pengecualian_bearer_wajib_token_admin_aktif_saat_cookie_ada(client):
    u_user = daftar_user_api(client, username="rina", email="rina@example.com", password="sandi-rina-88")
    user_id = u_user["user"]["id"]
    admin_api = client.post("/auth/login", json={"email": ADMIN_EMAIL, "password": ADMIN_PASS})
    assert admin_api.status_code == 200
    admin_bearer = admin_api.get_json()["access_token"]

    assert login_admin(client).status_code == 302

    # Header Bearer palsu + cookie admin aktif tanpa CSRF token -> wajib 403
    r_palsu_form = client.post(
        "/admin/properti/tambah",
        data={
            "lokasi": "Surabaya",
            "luas_m2": "120",
            "luas_bangunan": "90",
            "jumlah_kamar": "3",
            "jumlah_kamar_mandi": "2",
            "usia_bangunan": "5",
            "harga": "500000000",
        },
        headers={"Authorization": "Bearer token-palsu"},
        follow_redirects=False,
    )
    assert r_palsu_form.status_code == 403

    r_palsu_api = client.patch(
        f"/api/users/{user_id}",
        json={"is_active": False},
        headers={"Authorization": "Bearer token-palsu"},
    )
    assert r_palsu_api.status_code == 403

    # Bearer user biasa (bukan admin) + cookie admin aktif tanpa CSRF token -> wajib 403
    r_user_bearer = client.patch(
        f"/api/users/{user_id}",
        json={"is_active": False},
        headers={"Authorization": f"Bearer {u_user['access_token']}"},
    )
    assert r_user_bearer.status_code == 403

    # Bearer admin valid & aktif tanpa CSRF token -> diizinkan
    r_ok_api = client.patch(
        f"/api/users/{user_id}",
        json={"is_active": False},
        headers={"Authorization": f"Bearer {admin_bearer}"},
    )
    assert r_ok_api.status_code == 200
    assert r_ok_api.get_json()["is_active"] is False

    r_ok_form = client.post(
        "/admin/properti/tambah",
        data={
            "lokasi": "Surabaya",
            "luas_m2": "120",
            "luas_bangunan": "90",
            "jumlah_kamar": "3",
            "jumlah_kamar_mandi": "2",
            "usia_bangunan": "5",
            "harga": "500000000",
        },
        headers={"Authorization": f"Bearer {admin_bearer}"},
        follow_redirects=False,
    )
    assert r_ok_form.status_code == 302
    assert urlparse(r_ok_form.headers["Location"]).path == "/admin/properti"

# ------------------------------------------------------------------ 6. Impor CSV

def test_impor_csv_template_default_lewati_duplikat_dan_bom_titik_koma(client):
    tambah_properti_db(
        webapp.DB, kota="Surabaya", harga=300_000_000, kategori_harga="Mahal"
    )
    assert login_admin(client).status_code == 302
    csrf = ambil_csrf(client, "/admin/properti")

    # Template CSV: unduhan memuat header lengkap tanpa kolom usia.
    r_tpl = client.get("/admin/properti/template.csv")
    assert r_tpl.status_code == 200
    assert "text/csv" in r_tpl.headers["Content-Type"]
    assert "attachment" in r_tpl.headers["Content-Disposition"]
    isi_tpl = r_tpl.get_data(as_text=True)
    assert isi_tpl.startswith("\ufeff")
    assert (
        isi_tpl.lstrip("\ufeff").strip()
        == "lokasi,luas_m2,luas_bangunan,jumlah_kamar,jumlah_kamar_mandi,harga,kategori_harga"
    )

    # BOM + pemisah titik koma + nama kota kapital/spasi + kolom usia diabaikan.
    isi = (
        "\ufefflokasi;luas_m2;luas_bangunan;jumlah_kamar;jumlah_kamar_mandi;"
        "usia_bangunan;harga;kategori_harga\r\n"
        " surabaya ;200;80;3;2;5;200000000;\r\n"
        "SURABAYA;120;;4;3;2020;900000000;Mahal\r\n"
    )
    r1 = unggah_impor_csv(client, csrf, isi, lewati="1")
    assert r1.status_code == 200
    html1 = r1.get_data(as_text=True)
    assert "Impor CSV berhasil: 2 baris ditambahkan." in html1
    assert "Impor CSV berhasil" in html1

    # Pencarian kolom sumber `impor-csv` dan ringkasan jumlahnya.
    r_filter = client.get("/admin/properti?q=impor-csv&kolom=sumber")
    html_filter = r_filter.get_data(as_text=True)
    rows_filter = parse_data_table_rows(html_filter)
    assert len(rows_filter) == 2 and all(row[8] == "impor-csv" for row in rows_filter)
    assert "Impor CSV panel web" in html_filter

    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    total = con.execute("SELECT COUNT(*) c FROM properti").fetchone()["c"]
    assert total == 3
    impor = con.execute(
        "SELECT * FROM properti WHERE sumber = 'impor-csv' ORDER BY id"
    ).fetchall()
    assert len(impor) == 2
    assert impor[0]["lokasi"] == "Surabaya" and impor[0]["city_id"] is not None
    assert impor[0]["luas_m2"] == 200.0 and impor[0]["luas_bangunan"] == 80.0
    assert impor[0]["kategori_harga"] == "Murah"  # otomatis dari median kota
    # Nilai usia di CSV diterima, tetapi tidak disimpan ke kolom database.
    assert impor[0]["usia_bangunan"] is None
    assert impor[1]["luas_bangunan"] is None
    assert impor[1]["kategori_harga"] == "Mahal"  # override valid dipakai
    assert impor[1]["usia_bangunan"] is None
    con.close()

    # Impor ulang dengan opsi "lewati duplikat" aktif -> semua dilewati.
    r2 = unggah_impor_csv(client, csrf, isi, lewati="1")
    assert "Semua 2 baris dilewati karena duplikat persis." in r2.get_data(as_text=True)
    # Tanpa field `lewati_duplikat` pun default-nya tetap aktif (aman).
    r3 = unggah_impor_csv(client, csrf, isi)
    assert "dilewati karena duplikat persis" in r3.get_data(as_text=True)

    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 3
    # Bila pengguna melepas centang, baris yang sama boleh masuk lagi.
    con.close()
    r4 = unggah_impor_csv(client, csrf, isi, lewati="0")
    assert "2 baris ditambahkan" in r4.get_data(as_text=True)
    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 5
    assert con.execute(
        "SELECT COUNT(*) FROM properti WHERE sumber = 'impor-csv'"
    ).fetchone()[0] == 4
    con.close()


def test_impor_csv_rollback_semua_atau_tidak_dan_laporan_galat(client):
    assert login_admin(client).status_code == 302
    csrf = ambil_csrf(client, "/admin/properti")

    isi_campur = (
        "lokasi,luas_m2,luas_bangunan,jumlah_kamar,jumlah_kamar_mandi,harga,kategori_harga\r\n"
        "Surabaya,100,80,3,2,500000000,\r\n"
        "Atlantis,100,80,3,2,500000000,\r\n"
        "Surabaya,seratus,80,3,2,500000000,\r\n"
        "Surabaya,5,80,3,2,500000000,\r\n"
        "Surabaya,10,80,3,2,9900000000,\r\n"
        "Surabaya,100,80,3,2,500000000,Menengah\r\n"
    )
    r = unggah_impor_csv(client, csrf, isi_campur, next_url="/admin/properti?page=1")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "Impor dibatalkan (tidak ada data yang masuk)" in html
    # Laporan menyebut nomor baris + alasan; baris 2 valid tetap tidak masuk.
    for potongan in (
        "Baris 3",
        "Atlantis",
        "Baris 4",
        "luas_m2 harus berupa angka",
        "Baris 5",
        "minimal 10",
        "Baris 6",
        "harga per m2",
        "Baris 7",
        "kategori_harga",
    ):
        assert potongan in html, f"Laporan impor tidak memuat {potongan!r}"
    assert "Baris 2:" not in html
    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 0
    con.close()

    # Header tanpa kolom wajib -> ditolak bentuk berkas.
    r_kurang = unggah_impor_csv(
        client,
        csrf,
        "lokasi,luas_m2,jumlah_kamar,jumlah_kamar_mandi\r\nSurabaya,100,3,2\r\n",
    )
    assert "Kolom wajib tidak ditemukan: harga" in r_kurang.get_data(as_text=True)

    # Berkas > 2 MB ditolak sebelum diurai.
    r_besar = unggah_impor_csv(client, csrf, b"a" * (2 * 1024 * 1024 + 1))
    assert "melebihi batas 2 MB" in r_besar.get_data(as_text=True)

    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 0
    con.close()


def test_form_properti_tanpa_usia_dan_usia_historis_dipertahankan(client):
    user = daftar_user_api(client, username="dina", email="dina@example.com")
    pid = tambah_properti_db(
        webapp.DB,
        kota="Surabaya",
        harga=500_000_000,
        usia_bangunan=17,
        kategori_harga="Murah",
    )
    tambah_history_db(
        webapp.DB,
        user_id=user["user"]["id"],
        lokasi="Surabaya",
        estimasi_harga=550_000_000,
        usia_bangunan=10,
    )
    assert login_admin(client).status_code == 302

    html_properti = client.get("/admin/properti").get_data(as_text=True)
    assert 'id="tambah-usia"' not in html_properti
    assert 'id="ubah-usia"' not in html_properti
    assert "data-usia" not in html_properti
    assert "Usia bangunan (tahun)" not in html_properti
    assert '<th class="num">Usia</th>' not in html_properti

    html_dashboard = client.get("/admin").get_data(as_text=True)
    assert "usia_bangunan" not in html_dashboard
    assert "<th>Usia</th>" not in html_dashboard

    html_kualitas = client.get("/admin/kualitas").get_data(as_text=True)
    assert "Usia bangunan kosong" not in html_kualitas
    assert "usia_bangunan" not in html_kualitas

    html_riwayat = client.get("/admin/riwayat").get_data(as_text=True)
    assert "Usia 10 th" not in html_riwayat

    csrf = ambil_csrf(client, "/admin/properti")
    r_ubah = client.post(
        f"/admin/properti/{pid}/ubah",
        data={
            "_csrf_token": csrf,
            "next": "/admin/properti",
            "lokasi": "Surabaya",
            "luas_m2": "110",
            "luas_bangunan": "85",
            "jumlah_kamar": "4",
            "jumlah_kamar_mandi": "3",
            "usia_bangunan": "99",
            "harga": "650000000",
            "kategori_harga": "Mahal",
        },
        follow_redirects=False,
    )
    assert r_ubah.status_code == 302
    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    baris = con.execute("SELECT * FROM properti WHERE id = ?", (pid,)).fetchone()
    assert baris["luas_m2"] == 110.0 and baris["harga"] == 650_000_000.0
    assert baris["usia_bangunan"] == 17  # nilai historis tidak ditimpa/dihapus
    con.close()

    r_tambah = client.post(
        "/admin/properti/tambah",
        data={
            "_csrf_token": csrf,
            "next": "/admin/properti",
            "lokasi": "Surabaya",
            "luas_m2": "130",
            "luas_bangunan": "90",
            "jumlah_kamar": "3",
            "jumlah_kamar_mandi": "2",
            "usia_bangunan": "5",
            "harga": "700000000",
            "kategori_harga": "Murah",
        },
        follow_redirects=False,
    )
    assert r_tambah.status_code == 302
    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    baru = con.execute(
        "SELECT * FROM properti WHERE sumber = 'manual-web' ORDER BY id DESC LIMIT 1"
    ).fetchone()
    assert baru is not None and baru["lokasi"] == "Surabaya"
    assert baru["usia_bangunan"] is None
    con.close()


def test_tambah_properti_app_mengabaikan_usia_dan_edit_mempertahankannya(client):
    """Jalur lama `/properti` + `/api/properti/<id>` juga tanpa usia."""
    # Login panel lalu pakai token admin untuk API JSON.
    assert login_admin(client).status_code == 302
    token = client.post(
        "/auth/login", json={"email": ADMIN_EMAIL, "password": ADMIN_PASS}
    ).get_json()["access_token"]
    headers = {"Authorization": f"Bearer {token}"}
    r = client.post(
        "/properti",
        json={
            "lokasi": "Bekasi",
            "luas_m2": 120,
            "luas_bangunan": 90,
            "jumlah_kamar": 3,
            "jumlah_kamar_mandi": 2,
            "usia_bangunan": 7,
            "harga": 900_000_000,
        },
        headers=headers,
    )
    assert r.status_code == 302
    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    pid = con.execute("SELECT MAX(id) id FROM properti").fetchone()["id"]
    assert con.execute(
        "SELECT usia_bangunan FROM properti WHERE id = ?", (pid,)
    ).fetchone()[0] is None
    # Simulasikan baris lama yang masih menyimpan usia historis.
    con.execute("UPDATE properti SET usia_bangunan = 12 WHERE id = ?", (pid,))
    con.commit()
    con.close()
    r_put = client.put(
        f"/api/properti/{pid}",
        json={"luas_m2": 125, "usia_bangunan": 99},
        headers=headers,
    )
    assert r_put.status_code == 200
    con = sqlite3.connect(webapp.DB)
    row = con.execute(
        "SELECT luas_m2, usia_bangunan FROM properti WHERE id = ?", (pid,)
    ).fetchone()
    con.close()
    assert row[0] == 125.0 and row[1] == 12


# ------------------------------------------------------------------ 7. Visualisasi budget & dokumentasi

def test_visualisasi_budget_di_properti_dan_dashboard(client):
    user = daftar_user_api(client, username="eko", email="eko@example.com")
    for harga in (300, 420, 480, 500, 520, 700):
        tambah_properti_db(
            webapp.DB,
            kota="Surabaya",
            harga=harga * 1_000_000,
            kategori_harga="Murah" if harga < 500 else "Mahal",
        )
    uid = user["user"]["id"]
    tambah_history_db(
        webapp.DB, user_id=uid, lokasi="Surabaya", estimasi_harga=400_000_000,
        sumber="budget", budget=500_000_000,
    )
    tambah_history_db(
        webapp.DB, user_id=uid, lokasi="Surabaya", estimasi_harga=490_000_000,
        sumber="budget", budget=500_000_000,
    )
    tambah_history_db(
        webapp.DB, user_id=uid, lokasi="Bekasi", estimasi_harga=700_000_000,
        sumber="budget", budget=600_000_000,
    )
    tambah_history_db(
        webapp.DB, user_id=uid, lokasi="Surabaya", estimasi_harga=550_000_000,
    )
    assert login_admin(client).status_code == 302

    # Pencarian budget di halaman properti dihapus: parameter lama diabaikan
    r = client.get("/admin/properti?budget=500000000")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert "Histogram harga hasil filter" not in html
    assert "Selisih Budget" not in html

    r_dash = client.get("/admin")
    assert r_dash.status_code == 200
    html_dash = r_dash.get_data(as_text=True)
    assert "Cari rumah berdasarkan budget" in html_dash
    assert "3 dari 4 riwayat" in html_dash
    assert "Posisi estimasi terhadap budget" in html_dash
    assert "Kota teratas pencarian budget" in html_dash
    assert "75,0%" in html_dash
    assert "Rp 533,33 jt" in html_dash
    assert "Rp 1,60 M" in html_dash
    assert html_dash.count("33,3%") >= 3  # bawah / sesuai / atas masing-masing 1 dari 3


def test_dokumentasi_memuat_section_budget_dan_profil_kota(client):
    r = client.get("/dokumentasi")
    assert r.status_code == 200
    html = r.get_data(as_text=True)
    assert 'id="budget"' in html
    assert "Cari rumah dari budget" in html
    assert "/recommend-budget" in html
    assert "Profil kota untuk mengisi detail yang kosong" in html
    assert "Kabupaten Sidoarjo" in html  # dari cloud_ml/model/profil_kota.json
    assert "08 / Hal penting" in html and "09 / Catatan teknis" in html

def test_impor_csv_kategori_otomatis_memakai_median_seluruh_batch(client):
    """Kota yang belum punya data tetap mendapat kategori Murah/Mahal dari median batch."""
    assert login_admin(client).status_code == 302
    csrf = ambil_csrf(client, "/admin/properti")
    isi = (
        "lokasi,luas_m2,luas_bangunan,jumlah_kamar,jumlah_kamar_mandi,harga,kategori_harga\n"
        "Surabaya,100,80,3,2,100000000,\n"
        "Surabaya,100,80,3,2,300000000,\n"
        "Surabaya,100,80,3,2,500000000,Murah\n"
    )
    r = unggah_impor_csv(client, csrf, isi, lewati="1")
    assert "3 baris ditambahkan" in r.get_data(as_text=True)
    con = sqlite3.connect(webapp.DB)
    rows = con.execute(
        "SELECT harga, kategori_harga FROM properti ORDER BY harga"
    ).fetchall()
    con.close()
    # Median batch 300 jt: 100 jt -> Murah, 300 jt (>= median) -> Mahal,
    # sedangkan override eksplisit Murah tetap dihormati.
    assert rows == [(100_000_000.0, "Murah"), (300_000_000.0, "Mahal"), (500_000_000.0, "Murah")]

def test_berkas_demo_impor_valid_dan_kesalahan_sesuai_skenario(client):
    """Kedua berkas di `dataset/demo/` benar-benar siap dipakai saat demo."""
    assert login_admin(client).status_code == 302
    csrf = ambil_csrf(client, "/admin/properti")

    valid = open(
        os.path.join(AKAR, "dataset", "demo", "impor_demo_valid.csv"), "rb"
    ).read()
    r = unggah_impor_csv(
        client, csrf, valid, nama="impor_demo_valid.csv", lewati="1"
    )
    assert "Impor CSV berhasil: 28 baris ditambahkan." in r.get_data(as_text=True)

    con = sqlite3.connect(webapp.DB)
    con.row_factory = sqlite3.Row
    rows = con.execute(
        "SELECT usia_bangunan, luas_bangunan, kategori_harga FROM properti"
        " WHERE sumber = 'impor-csv'"
    ).fetchall()
    con.close()
    assert len(rows) == 28
    assert all(r["usia_bangunan"] is None for r in rows)
    assert sum(1 for r in rows if r["luas_bangunan"] is None) == 1
    assert all(r["kategori_harga"] in ("Murah", "Mahal") for r in rows)

    r_ulang = unggah_impor_csv(
        client, csrf, valid, nama="impor_demo_valid.csv", lewati="1"
    )
    assert "Semua 28 baris dilewati karena duplikat persis." in r_ulang.get_data(
        as_text=True
    )

    salah = open(
        os.path.join(AKAR, "dataset", "demo", "impor_demo_kesalahan.csv"), "rb"
    ).read()
    r_salah = unggah_impor_csv(
        client, csrf, salah, nama="impor_demo_kesalahan.csv", lewati="1"
    )
    html_salah = r_salah.get_data(as_text=True)
    assert "Impor dibatalkan (tidak ada data yang masuk)" in html_salah
    for baris in ("Baris 2", "Baris 3", "Baris 4", "Baris 5", "Baris 6"):
        assert baris in html_salah
    con = sqlite3.connect(webapp.DB)
    assert con.execute("SELECT COUNT(*) FROM properti").fetchone()[0] == 28
    con.close()

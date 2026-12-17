import hmac
import json
import os
import re
import secrets
import sqlite3
import sys
from datetime import datetime, timezone
from functools import wraps

from flask import (Flask, abort, g, jsonify, make_response, redirect,
                   render_template, request, send_from_directory, session, url_for)
from flask_cors import CORS
from jinja2 import Undefined

BASE = os.path.dirname(os.path.abspath(__file__))
AKAR = os.path.dirname(BASE)
for jalur in (BASE, AKAR):
    if jalur not in sys.path:  # database/ berdampingan dengan web/, tanpa __init__.py
        sys.path.insert(0, jalur)

from account_sync import synchronize, put_record
from admin_panel import create_admin_blueprint, render_dashboard  # noqa: E402
from database.auth import (BATAS_DAFTAR_IP, BATAS_GOOGLE_IP,  # noqa: E402
                           BATAS_KIRIM_KODE_EMAIL, BATAS_KIRIM_KODE_IP,
                           BATAS_LOGIN_EMAIL, BATAS_LOGIN_IP, BATAS_LUPA_EMAIL,
                           BATAS_LUPA_IP, BATAS_REFRESH_IP,
                           BATAS_VERIFIKASI_EMAIL, BATAS_VERIFIKASI_IP,
                           KODE_KEDALUARSA, KODE_OK, KODE_SALAH,
                           KODE_TERLALU_BANYAK, KODE_TIDAK_ADA,
                           PURPOSE_DAFTAR, PURPOSE_KODE, PURPOSE_LUPA_SANDI,
                           RE_EMAIL, STATUS_BELUM_VERIFIKASI, STATUS_DAUR_ULANG,
                           STATUS_NONAKTIF, STATUS_OK, STATUS_PENGGUNAAN_ULTANG,
                           ambil_user, baca_access_token, batas_percobaan,
                           buat_kode_email, buat_user, buat_user_google, buka_sesi,
                           cabut_sesi, cabut_sesi_id, cabut_sesi_lain,
                           cari_user_google, cek_kode_email, daftar_sesi,
                           ganti_sandi, hapus_percobaan, kedaluarsa_refresh, masuk,
                           pastikan_admin, sandi_benar, tandai_email_terverifikasi,
                           tautkan_google, tukar_refresh_token, ubah_username,
                           verifikasi)
from google_auth import (GoogleAuthConfigError, GoogleAuthError,  # noqa: E402
                         verifikasi_id_token)
from mailer import MailError, kirim_kode_email  # noqa: E402

DB = os.getenv("RP_DB", os.path.join(BASE, "..", "database", "properti.db"))
DOK_JSON = os.path.join(BASE, "static", "dokumentasi", "dokumentasi.json")
DOCS_DIR = os.path.join(BASE, "..", "docs")
PERBANDINGAN_DIR = os.path.join(DOCS_DIR, "perbandingan_output")

PERBANDINGAN_BERKAS = {
    "01_persiapan_data.ipynb": "docs",
    "02_perbandingan_regresi.ipynb": "docs",
    "03_perbandingan_klasifikasi.ipynb": "docs",
    "04_kesimpulan.ipynb": "docs",
    "regression_summary.json": "output",
    "classification_summary.json": "output",
    "kesimpulan.json": "output",
    "age_feature_test.json": "output",
    "fingerprint.json": "output",
    "regression_results_holdout.csv": "output",
    "regression_results_cv.csv": "output",
    "classification_results_holdout.csv": "output",
    "classification_results_cv.csv": "output",
}

# Batas kewarasan data latih, sengaja sama dengan MAKS_HARGA_PER_M2 / MIN_LUAS_TANAH di
# ml/train.py dan database/seed.py. Baris di luar batas ini dibuang saat latih, jadi
# menolaknya di pintu masuk lebih jujur daripada menyimpan data yang nanti hilang diam-diam.
MIN_LUAS_TANAH = 10
MAKS_HARGA_PER_M2 = 1e8
MAKS_LUAS_BANGUNAN = 100_000
MAKS_JUMLAH_KAMAR = 50

# Daftar kota dibaca dari tabel `cities` (sumber kebenaran tunggal).
# Fallback ke DISTINCT lokasi bila DB belum dimigrasi (era string lama).
def city_options(con):
    try:
        rows = con.execute(
            "SELECT nama FROM cities WHERE status='aktif' ORDER BY nama").fetchall()
        return [r["nama"] for r in rows]
    except sqlite3.OperationalError:
        return [r["lokasi"] for r in con.execute(
            "SELECT DISTINCT lokasi FROM properti ORDER BY lokasi").fetchall()]


def city_id_for(con, nama):
    try:
        r = con.execute(
            "SELECT id FROM cities WHERE nama=? AND status='aktif'", (nama,)).fetchone()
    except sqlite3.OperationalError:
        return None
    return r["id"] if r else None


def kategori_dari_median(con, city_id, harga):
    """Hitung kategori Murah/Mahal dari median harga kota kanonik."""
    med = con.execute(
        "SELECT harga FROM properti WHERE city_id=?", (city_id,)).fetchall()
    vals = sorted(r[0] for r in med)
    if not vals:
        return None
    mid = len(vals) // 2
    m = vals[mid] if len(vals) % 2 else (vals[mid - 1] + vals[mid]) / 2
    return "Mahal" if harga >= m else "Murah"

# Akun admin berasal dari tabel `users` (dibuat dari env ADMIN_EMAIL/ADMIN_USERNAME/
# ADMIN_PASSWORD oleh database/auth.py). Panel yang hanya mengirim satu kolom password
# tetap bisa masuk: selama email kosong, ADMIN_EMAIL dipakai sebagai patokan.
ADMIN_EMAIL_BAWAAN = "admin@rumahpoint.local"


def _secret_key():
    # Secret harus stabil antar-worker gunicorn: env dulu, lalu file persisten.
    key = os.getenv("SECRET_KEY")
    if key:
        return key
    path = os.path.join(BASE, ".secret_key")
    if os.path.exists(path):
        with open(path, encoding="utf-8") as f:
            return f.read().strip()
    key = secrets.token_hex(32)
    with open(path, "w", encoding="utf-8") as f:
        f.write(key)
    return key


app = Flask(__name__)
app.secret_key = _secret_key()
app.config.update(
    SESSION_COOKIE_HTTPONLY=True,
    SESSION_COOKIE_SAMESITE="Lax",
    # Origin VPS hanya dijangkau lewat Cloudflare Tunnel (HTTPS): set
    # RP_COOKIE_SECURE=1 di sana. Default 0 supaya http://localhost dev tetap jalan.
    SESSION_COOKIE_SECURE=os.getenv("RP_COOKIE_SECURE", "0") == "1",
)

# /auth/* dan /history dipanggil build web mobile lintas origin (cookie sesi admin tidak).
CORS(app, resources={r"/auth/*": {"origins": "*"}, r"/history": {"origins": "*"},
                    r"/history/": {"origins": "*"}, r"/account/*": {"origins": "*"}, r"/stats": {"origins": "*"}})


@app.after_request
def header_keamanan(resp):
    resp.headers.setdefault("X-Content-Type-Options", "nosniff")
    resp.headers.setdefault("X-Frame-Options", "DENY")
    resp.headers.setdefault("Referrer-Policy", "same-origin")
    return resp


def csrf_token():
    """Token CSRF per sesi panel admin; dibuat saat pertama dibutuhkan."""
    token = session.get("_csrf_token")
    if not token:
        token = secrets.token_urlsafe(32)
        session["_csrf_token"] = token
    return token


@app.context_processor
def inject_csrf():
    return {"csrf_token": csrf_token}


@app.before_request
def cek_csrf_panel():
    """Proteksi CSRF khusus request tulis yang memakai cookie sesi panel admin."""
    if request.method not in ("POST", "PUT", "PATCH", "DELETE"):
        return None
    if not session.get("admin"):
        return None
    if request.headers.get("Authorization", "").startswith("Bearer "):
        klaim = klaim_access()
        if klaim and klaim.get("role") == "admin" and identitas_aktif(klaim):
            return None
    if (
        request.path == "/admin/login"
        or request.path == "/history"
        or request.path.startswith(("/auth/", "/history/", "/account/"))
    ):
        return None

    harapan = session.get("_csrf_token") or ""
    dikirim = (
        request.form.get("_csrf_token")
        or request.headers.get("X-CSRF-Token")
        or ""
    )
    if harapan and dikirim and hmac.compare_digest(str(harapan), str(dikirim)):
        return None

    pesan = "token keamanan tidak valid, muat ulang halaman"
    wants_json = (
        request.path.startswith("/api/")
        or request.is_json
        or "application/json" in request.headers.get("Accept", "")
    )
    if wants_json:
        return jsonify({"error": pesan}), 403
    return make_response(pesan, 403)

BULAN = ("Januari", "Februari", "Maret", "April", "Mei", "Juni", "Juli",
         "Agustus", "September", "Oktober", "November", "Desember")


def _kosong(value):
    return value is None or isinstance(value, Undefined)


def angka(value):
    if _kosong(value):
        return "—"
    try:
        number = int(round(float(value)))
    except (TypeError, ValueError):
        return "—"
    return f"{number:,}".replace(",", ".")


def desimal(value, digits=4):
    if _kosong(value):
        return "—"
    try:
        number = float(value)
    except (TypeError, ValueError):
        return "—"
    text = f"{number:,.{digits}f}"
    return text.replace(",", "_").replace(".", ",").replace("_", ".")


def desimal_bertanda(value, digits=4):
    if _kosong(value):
        return "—"
    try:
        number = float(value)
    except (TypeError, ValueError):
        return "—"
    text = f"{number:+,.{digits}f}"
    return text.replace(",", "_").replace(".", ",").replace("_", ".")


def rupiah(value):
    if _kosong(value):
        return "—"
    try:
        return "Rp " + angka(value)
    except (TypeError, ValueError):
        return "—"


def rupiah_pendek(value):
    if _kosong(value):
        return "—"
    try:
        number = float(value)
    except (TypeError, ValueError):
        return "—"
    if number >= 1e12:
        return f"Rp {desimal(number / 1e12, 2)} T"
    if number >= 1e9:
        return f"Rp {desimal(number / 1e9, 2)} M"
    if number >= 1e6:
        return f"Rp {desimal(number / 1e6, 2)} jt"
    return f"Rp {angka(number)}"


def rupiah_pendek_bertanda(value):
    if _kosong(value):
        return "—"
    try:
        number = float(value)
    except (TypeError, ValueError):
        return "—"
    tanda = "+" if number > 0 else ("-" if number < 0 else "")
    return tanda + rupiah_pendek(abs(number))


def persen(value, digits=2):
    if _kosong(value):
        return "—"
    try:
        return f"{desimal(float(value) * 100, digits)}%"
    except (TypeError, ValueError):
        return "—"


def tanggal(value):
    if _kosong(value) or not value:
        return "—"
    try:
        dt = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
        dt = dt.astimezone(timezone.utc)
    except (TypeError, ValueError):
        return str(value)
    return f"{dt.day} {BULAN[dt.month - 1]} {dt.year}, {dt:%H.%M} UTC"


app.jinja_env.filters.update({
    "angka": angka,
    "desimal": desimal,
    "desimal_bertanda": desimal_bertanda,
    "rupiah": rupiah,
    "rupiah_pendek": rupiah_pendek,
    "rupiah_pendek_bertanda": rupiah_pendek_bertanda,
    "persen": persen,
    "tanggal": tanggal,
})


def load_dok():
    if not os.path.exists(DOK_JSON):
        return None
    try:
        with open(DOK_JSON, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError):
        return None


def landing_fakta(dok):
    if not dok:
        return None
    ringkasan = dok.get("ringkasan", {})
    praproses = dok.get("praproses") or []
    evaluasi = dok.get("evaluasi_jujur", {})
    galat = evaluasi.get("galat", {})
    cakupan = dok.get("data", {}).get("cakupan", {})
    split = ringkasan.get("split_uji", {})
    baris_mentah = praproses[0].get("sebelum") if praproses else ringkasan.get("baris_mentah")
    baris_latih = ringkasan.get("baris_dilatih")
    try:
        baris_dibuang = int(baris_mentah) - int(baris_latih)
    except (TypeError, ValueError):
        baris_dibuang = None
    return {
        "baris_mentah": baris_mentah,
        "baris_latih": baris_latih,
        "baris_dibuang": baris_dibuang,
        "nama_lokasi": ringkasan.get("nama_lokasi"),
        "uji": evaluasi.get("uji_bersih", split.get("n_uji")),
        "r2": ringkasan.get("metrik_produksi_bersih", {}).get("r2"),
        "mae_rupiah": ringkasan.get("metrik_produksi_bersih", {}).get("mae_rupiah"),
        "akurasi": ringkasan.get("klasifikasi_bersih", {}).get("accuracy"),
        "p50": galat.get("p50"),
        "p75": galat.get("p75"),
        "p90": galat.get("p90"),
        "pita": galat.get("pita_25_persen_tertutup"),
        "lebih_3x": galat.get("persen_lebih_3x"),
        "aman": cakupan.get("aman_n_ge_100"),
        "entitas": cakupan.get("entitas_asset"),
        "sumber": dok.get("data", {}).get("sumber", []),
    }


GRAFIK_SEDERHANA = {
    "01-harga.svg": (
        "Mengapa harga diubah skalanya",
        "Harga rumah sangat bervariasi. Model mengubah skala harga agar pola lebih mudah dipelajari.",
    ),
    "02-luas.svg": (
        "Data luas yang kosong",
        "Sebagian data luas tidak lengkap. Nilai yang kosong diisi dengan nilai tengah agar tetap bisa dipakai.",
    ),
    "03-cakupan.svg": (
        "Sebaran data per wilayah",
        "Tidak semua kota punya jumlah data yang sama. Garis 100 adalah batas minimal agar hasil lebih dapat diandalkan.",
    ),
    "04-kurva-belajar.svg": (
        "Mengapa batasnya 100 rumah",
        "Kota dengan data sedikit cenderung punya selisih lebih besar. Setelah sekitar 100 data, hasilnya lebih stabil.",
    ),
    "05-galat.svg": (
        "Seberapa dekat perkiraan dengan harga asli",
        "Semakin dekat titik ke garis, semakin dekat perkiraan dengan harga asli. Sebagian prediksi tetap bisa jauh.",
    ),
    "06-konfusi.svg": (
        "Tebakan Murah dan Mahal",
        "Sebagian besar tebakan Murah atau Mahal sesuai dengan data pengujian. Kesalahan tetap ada di kedua arah.",
    ),
    "07-importance.svg": (
        "Data yang paling memengaruhi perkiraan",
        "Lokasi adalah informasi yang paling sering membantu model membedakan harga.",
    ),
}


def _svg_size(filename):
    path = os.path.join(BASE, "static", "dokumentasi", filename)
    try:
        with open(path, encoding="utf-8") as f:
            head = f.read(800)
    except OSError:
        return None, None
    match = re.search(
        r'viewBox="\s*[-\d.]+\s+[-\d.]+\s+([\d.]+)\s+([\d.]+)"', head)
    if not match:
        return None, None
    try:
        return round(float(match.group(1))), round(float(match.group(2)))
    except ValueError:
        return None, None


def _grafik_dengan_ukuran(grafik):
    hasil = []
    for g in grafik:
        lebar, tinggi = _svg_size(g.get("file", ""))
        judul_sederhana, keterangan_sederhana = GRAFIK_SEDERHANA.get(g.get("file", ""), (None, None))
        hasil.append({
            **g,
            "lebar": lebar,
            "tinggi": tinggi,
            "judul_sederhana": judul_sederhana,
            "keterangan_sederhana": keterangan_sederhana,
        })
    return hasil


def dokumentasi_konteks(dok):
    ringkasan = dok.get("ringkasan", {})
    praproses = dok.get("praproses", [])
    data = dok.get("data", {})
    evaluasi = dok.get("evaluasi_jujur", {})
    provinsi = data.get("provinsi_teratas", [])
    max_prov = max((p.get("baris", 0) for p in provinsi), default=1)
    baris_mentah = praproses[0].get("sebelum") if praproses else ringkasan.get("baris_mentah")
    grafik = [
        g for g in dok.get("grafik", [])
        if g.get("file") != "08-perbandingan.svg"
    ]
    return {
        "dibuat_pada": tanggal(dok.get("dibuat_pada")),
        "baris_mentah": baris_mentah,
        "baris_latih": ringkasan.get("baris_dilatih"),
        "sumber": data.get("sumber", []),
        "provinsi": provinsi,
        "max_prov": max_prov,
        "cakupan": data.get("cakupan", {}),
        "lisensi": data.get("lisensi", []),
        "praproses": praproses,
        "grafik": _grafik_dengan_ukuran(grafik),
        "galat": evaluasi.get("galat", {}),
        "kota": evaluasi.get("kota", {}),
        "keterbatasan": dok.get("keterbatasan", []),
        "provenance": dok.get("provenance", {}),
    }


def _baca_json(path):
    if not os.path.exists(path):
        return None
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError):
        return None


def load_perbandingan():
    regresi = _baca_json(os.path.join(PERBANDINGAN_DIR, "regression_summary.json"))
    klasifikasi = _baca_json(os.path.join(PERBANDINGAN_DIR, "classification_summary.json"))
    kesimpulan = _baca_json(os.path.join(PERBANDINGAN_DIR, "kesimpulan.json"))
    if not (regresi and klasifikasi and kesimpulan):
        return None
    return {
        "regresi": regresi,
        "klasifikasi": klasifikasi,
        "kesimpulan": kesimpulan,
        "fingerprint": _baca_json(os.path.join(PERBANDINGAN_DIR, "fingerprint.json")),
    }


def _indeks_model(rows):
    return {row.get("model"): row for row in rows}


def perbandingan_konteks(data, dok):
    regresi = data["regresi"]
    klasifikasi = data["klasifikasi"]
    kesimpulan = data["kesimpulan"]
    fingerprint = data.get("fingerprint") or {}
    reg_holdout = _indeks_model(kesimpulan.get("regresi", {}).get("holdout", []))
    reg_cv = _indeks_model(kesimpulan.get("regresi", {}).get("cv", []))
    cls_holdout = _indeks_model(kesimpulan.get("klasifikasi", {}).get("holdout", []))
    cls_cv = _indeks_model(kesimpulan.get("klasifikasi", {}).get("cv", []))
    reg_rows = []
    for rank, nama in enumerate(regresi.get("winner", {}).get("ranking", []), 1):
        holdout = reg_holdout.get(nama)
        cv = reg_cv.get(nama)
        if holdout and cv:
            reg_rows.append({"rank": rank, "holdout": holdout, "cv": cv})
    cls_rows = []
    for rank, nama in enumerate(klasifikasi.get("winner", {}).get("ranking", []), 1):
        holdout = cls_holdout.get(nama)
        cv = cls_cv.get(nama)
        if holdout and cv:
            cls_rows.append({"rank": rank, "holdout": holdout, "cv": cv})
    usia = regresi.get("age_test", {})
    usia_rows = []
    for label, kunci in (("Tanpa usia", "tanpa_usia"), ("Dengan usia", "dengan_usia")):
        hasil = usia.get("results", {}).get(kunci, {})
        holdout = hasil.get("holdout", {})
        cv = hasil.get("cv", {})
        usia_rows.append({
            "label": label,
            "r2_holdout": holdout.get("r2_log10"),
            "mae_holdout": holdout.get("mae_rupiah"),
            "r2_cv": cv.get("r2_log10_mean"),
            "mae_cv": cv.get("mae_rupiah_mean"),
        })
    jurnal = []
    for item in kesimpulan.get("jurnal", []):
        jurnal.append({
            **item,
            "sama": item.get("pemenang") == regresi.get("winner", {}).get("model"),
        })
    ringkasan = (dok or {}).get("ringkasan", {})
    produksi = {
        "baris": ringkasan.get("baris_mentah"),
        "uji": ringkasan.get("metrik_produksi_bersih", {}).get("n"),
        "r2": ringkasan.get("metrik_produksi_bersih", {}).get("r2"),
        "mae": ringkasan.get("metrik_produksi_bersih", {}).get("mae_rupiah"),
        "akurasi": ringkasan.get("klasifikasi_bersih", {}).get("accuracy"),
    }
    sidik_jari = kesimpulan.get("sidik_jari", {})
    reg_winner = regresi.get("winner", {})
    cls_winner = klasifikasi.get("winner", {})
    eksperimen = {
        "baris": sidik_jari.get("clean_rows"),
        "uji": sidik_jari.get("n_test"),
        "r2": reg_winner.get("r2_log10_holdout"),
        "mae": reg_winner.get("mae_rupiah_holdout"),
        "akurasi": cls_winner.get("accuracy_holdout"),
    }
    max_reg = max((r["cv"].get("r2_log10_mean") or 0) for r in reg_rows) or 1
    max_cls = max((r["cv"].get("f1_macro_mean") or 0) for r in cls_rows) or 1
    for row in reg_rows:
        row["bar"] = round((row["cv"].get("r2_log10_mean") or 0) / max_reg * 100, 1)
    for row in cls_rows:
        row["bar"] = round((row["cv"].get("f1_macro_mean") or 0) / max_cls * 100, 1)
    return {
        "protokol": regresi.get("protocol", {}),
        "klasifikasi_protokol": klasifikasi.get("protocol", {}),
        "sidik_jari": sidik_jari,
        "fingerprint": fingerprint,
        "regresi_winner": reg_winner,
        "klasifikasi_winner": cls_winner,
        "regresi_models": reg_rows,
        "klasifikasi_models": cls_rows,
        "usia": usia,
        "usia_rows": usia_rows,
        "jurnal": jurnal,
        "jurnal_sama": sum(1 for item in jurnal if item["sama"]),
        "jurnal_total": len(jurnal),
        "catatan": kesimpulan.get("catatan", []),
        "baseline_akurasi": klasifikasi.get("baseline_akurasi_kelas_mayoritas"),
        "produksi": produksi,
        "eksperimen": eksperimen,
    }


def _profil_budget_ringkas():
    """Ambil beberapa profil kota dari `profil_kota.json` untuk ilustrasi dokumentasi."""
    data = _baca_json(os.path.join(AKAR, "cloud_ml", "model", "profil_kota.json"))
    if not isinstance(data, dict):
        return []
    hasil = []
    for nama, p in data.items():
        if not isinstance(p, dict):
            continue
        try:
            n = int(p.get("n") or 0)
        except (TypeError, ValueError):
            n = 0
        hasil.append({
            "nama": nama,
            "provinsi": p.get("provinsi") or "",
            "n": n,
            "median_harga": p.get("median_harga"),
            "median_harga_per_m2": p.get("median_harga_per_m2"),
            "median_luas_m2": p.get("median_luas_m2"),
            "median_luas_bangunan": p.get("median_luas_bangunan"),
            "median_kamar": p.get("median_kamar"),
            "median_kamar_mandi": p.get("median_kamar_mandi"),
        })
    hasil.sort(key=lambda item: (-item["n"], item["nama"]))
    hasil = hasil[:6]
    maks = max((item["median_harga"] or 0 for item in hasil), default=0) or 1
    for item in hasil:
        item["persen_bar"] = round(((item["median_harga"] or 0) / maks) * 100, 1)
    return hasil

def ringkasan_dataset(con):
    """Ringkasan tabel `properti` - satu sumber untuk panel /admin dan GET /stats."""
    return con.execute(
        "SELECT COUNT(*) total, COUNT(DISTINCT city_id) kota,"
        " SUM(CASE WHEN kategori_harga='Murah' THEN 1 ELSE 0 END) murah,"
        " SUM(CASE WHEN kategori_harga='Mahal' THEN 1 ELSE 0 END) mahal"
        " FROM properti").fetchone()


def klaim_access():
    """Klaim JWT dari header `Authorization: Bearer ...`; None bila tidak ada/tidak sah."""
    header = request.headers.get("Authorization", "")
    if not header.startswith("Bearer "):
        return None
    return baca_access_token(header[len("Bearer "):].strip())


def login_required(view):
    """Area admin: sesi cookie panel web ATAU access token dengan role=admin.

    Keduanya divalidasi ulang ke tabel users: akun yang dinonaktifkan langsung
    kehilangan akses, bukan menunggu cookie/tab ditutup atau token kedaluarsa.
    """
    @wraps(view)
    def wrapped(*args, **kwargs):
        admin_id = id_admin_sesi()
        if admin_id is not None:
            if panel_aktif(admin_id):
                return view(*args, **kwargs)
            session.clear()
            if request.path.startswith("/api/"):
                return jsonify({"error": "sesi berakhir"}), 401
            return redirect(url_for("login"))
        klaim = klaim_access()
        if klaim and klaim.get("role") == "admin" and identitas_aktif(klaim):
            g.user = klaim
            return view(*args, **kwargs)
        if request.path.startswith("/api/"):
            return jsonify({"error": "unauthorized"}), 401
        return redirect(url_for("login"))
    return wrapped


def admin_required(view):
    """Endpoint JSON khusus admin: 401 bila identitas tidak dikenal, 403 bila bukan admin."""
    @wraps(view)
    def wrapped(*args, **kwargs):
        admin_id = id_admin_sesi()
        if admin_id is not None and panel_aktif(admin_id):
            return view(*args, **kwargs)
        klaim = klaim_access()
        if not klaim:
            return jsonify({"error": "butuh access token"}), 401
        if not identitas_aktif(klaim):
            return jsonify({"error": "akun nonaktif atau tidak ada"}), 401
        if klaim.get("role") != "admin":
            return jsonify({"error": "khusus role admin"}), 403
        g.user = klaim
        return view(*args, **kwargs)
    return wrapped


def user_required(view):
    """Endpoint riwayat milik sendiri: klaim JWT dipakai sebagai satu-satunya filter user."""
    @wraps(view)
    def wrapped(*args, **kwargs):
        klaim = klaim_access()
        if not klaim:
            return jsonify({"error": "token tidak sah atau kedaluarsa"}), 401
        if not identitas_aktif(klaim):
            return jsonify({"error": "akun nonaktif atau tidak ada"}), 401
        g.user = klaim
        return view(*args, **kwargs)
    return wrapped


def db():
    con = sqlite3.connect(DB)
    con.row_factory = sqlite3.Row
    return con


def ada_tabel(con, nama):
    return con.execute("SELECT 1 FROM sqlite_master WHERE type='table' AND name=?",
                       (nama,)).fetchone() is not None


def payload():
    """Terima JSON (mobile) maupun form-urlencoded (uji cepat / formulir)."""
    return request.get_json(silent=True) or request.form.to_dict() or {}


def sinyal_perangkat():
    return (request.headers.get("User-Agent"), ip_klien())


def ip_klien():
    """Cloudflare Tunnel meneruskan IP asli di CF-Connecting-IP; remote_addr selalu
    127.0.0.1 di balik cloudflared, jadi remote_addr saja menyatukan semua pengguna
    ke satu kunci rate-limit."""
    return (request.headers.get("CF-Connecting-IP")
            or request.remote_addr or "-")


def identitas_aktif(klaim):
    """Akun di klaim token masih ada dan aktif (satu query per request)."""
    con = db()
    try:
        baris = con.execute("SELECT is_active FROM users WHERE id=?",
                            (int(klaim["sub"]),)).fetchone()
    except (sqlite3.Error, KeyError, ValueError):
        return False
    finally:
        con.close()
    return baris is not None and bool(baris["is_active"])


def panel_aktif(user_id):
    """Sesi cookie panel hanya sah bila akunnya masih admin aktif."""
    con = db()
    try:
        baris = con.execute("SELECT 1 FROM users WHERE id=? AND role='admin'"
                            " AND is_active=1", (user_id,)).fetchone()
    except sqlite3.Error:
        return False
    finally:
        con.close()
    return baris is not None


def id_admin_sesi():
    """ID admin dari sesi cookie panel.

    Versi panel lama menyimpan `session["admin"] = True` (boolean). Kode baru
    mengharapkan dict ber-`id`; nilai non-dict dibuang dan sesi dikosongkan
    supaya user diarahkan login ulang, bukan jatuh ke AttributeError.
    """
    nilai = session.get("admin")
    if isinstance(nilai, dict):
        return nilai.get("id")
    if nilai is not None:
        session.clear()
    return None


def kena_batas(con, kunci, batas, pesan):
    """None bila masih boleh; respons 429 + Retry-After bila batas tercapai."""
    maks, jendela = batas
    diizinkan, tunggu = batas_percobaan(con, kunci, maks, jendela)
    if diizinkan:
        return None
    resp = jsonify({"error": pesan, "retry_setelah_detik": tunggu})
    resp.status_code = 429
    resp.headers["Retry-After"] = str(tunggu)
    return resp


def num(p, key):
    """Wajib angka: raise ValueError bila isinya bukan angka."""
    v = p.get(key)
    if v in (None, ""):
        return None
    try:
        return float(v)
    except (TypeError, ValueError):
        raise ValueError(f"{key} harus angka")


def num_pas(p, key):
    """Kolom opsi numerik: terima int/float saja. String format cloud ('Rp 1,2 M')
    sengaja diabaikan - memaksa angka dari teks itu menghasilkan data sampah."""
    v = p.get(key)
    return float(v) if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def id_aktif():
    """user_id dari klaim access token (klaim `sub` disimpan sebagai string)."""
    return int(g.user["sub"])


def id_admin():
    """ID pemanggil admin, baik lewat Bearer maupun sesi cookie panel."""
    if getattr(g, "user", None):
        return int(g.user["sub"])
    return id_admin_sesi()


def required_fields(payload):
    req = ["lokasi", "luas_m2", "jumlah_kamar", "jumlah_kamar_mandi", "harga"]
    return [k for k in req if payload.get(k) in (None, "")]


def _bulat(nilai, nama, maks=None):
    """Angka bulat >= 0; None bila kosong. ValueError berisi pesan siap dikirim 400."""
    if nilai is None:
        return None
    if nilai != int(nilai):
        raise ValueError(f"{nama} harus bilangan bulat")
    nilai = int(nilai)
    if nilai < 0:
        raise ValueError(f"{nama} tidak boleh negatif")
    if maks is not None and nilai > maks:
        raise ValueError(f"{nama} maksimal {maks}")
    return nilai


def validasi_latih(payload):
    """Cast + validasi angka data latih dari panel admin. Kembalikan (nilai, galat).

    `galat` berupa pesan siap dikirim sebagai 400. Batasnya sengaja sama dengan
    ml/train.py dan database/seed.py: baris di luar batas itu dibuang saat latih,
    sehingga menyimpannya di DB hanya menciptakan data yang hilang tanpa jejak nanti.

    Catatan penting: formulir admin memakai `<input type="number">`, jadi browser sudah
    menormalkan "1.600" menjadi "1.6" sebelum dikirim. Niat asli pengguna tidak bisa
    dipulihkan dari string itu; karena itu yang menangkap kesalahan ketik adalah
    pemeriksaan rentang di sini (1,6 m2 < MIN_LUAS_TANAH), bukan parser angka.
    """
    try:
        luas_m2 = num(payload, "luas_m2")
        harga = num(payload, "harga")
        luas_bangunan = num(payload, "luas_bangunan")
        kamar = _bulat(num(payload, "jumlah_kamar"), "jumlah_kamar", MAKS_JUMLAH_KAMAR)
        kamar_mandi = _bulat(num(payload, "jumlah_kamar_mandi"),
                             "jumlah_kamar_mandi", MAKS_JUMLAH_KAMAR)
    except ValueError as galat:
        return None, str(galat)

    if luas_m2 is None or luas_m2 < MIN_LUAS_TANAH:
        return None, (f"luas_m2 minimal {MIN_LUAS_TANAH} m2 "
                      f"(batas yang sama dengan data latih)")
    if harga is None or harga <= 0:
        return None, "harga harus lebih besar dari 0"
    if harga / luas_m2 > MAKS_HARGA_PER_M2:
        return None, (f"harga per m2 melebihi Rp {MAKS_HARGA_PER_M2:,.0f} "
                      f"(batas yang sama dengan data latih)")
    if luas_bangunan is not None:
        if luas_bangunan <= 0:
            luas_bangunan = None  # 0 berarti "tidak diketahui", bukan luas nol
        elif luas_bangunan > MAKS_LUAS_BANGUNAN:
            return None, f"luas_bangunan maksimal {MAKS_LUAS_BANGUNAN:,} m2"
    return {
        "luas_m2": luas_m2,
        "harga": harga,
        "luas_bangunan": luas_bangunan,
        "jumlah_kamar": kamar,
        "jumlah_kamar_mandi": kamar_mandi,
    }, None


@app.get("/")
def landing():
    fakta = landing_fakta(load_dok())
    return render_template("landing.html", fakta=fakta)


@app.get("/dokumentasi")
def dokumentasi():
    dok = load_dok()
    segar, count = None, None
    if dok:
        try:
            con = db()
            count = con.execute("SELECT COUNT(*) c FROM properti").fetchone()["c"]
            con.close()
            segar = count == dok.get("provenance", {}).get("jumlah_baris")
        except sqlite3.Error:
            segar = None
    konteks = dokumentasi_konteks(dok) if dok else {}
    konteks["profil_budget"] = _profil_budget_ringkas()
    return render_template(
        "dokumentasi.html", dok=dok, segar=segar, count=count, **konteks
    )


@app.get("/dokumentasi/perbandingan")
def dokumentasi_perbandingan():
    data = load_perbandingan()
    konteks = perbandingan_konteks(data, load_dok()) if data else {}
    return render_template(
        "perbandingan.html", perbandingan=data, **konteks
    )


@app.get("/dokumentasi/perbandingan/berkas/<nama>")
def unduh_perbandingan(nama):
    lokasi = PERBANDINGAN_BERKAS.get(nama)
    if lokasi is None:
        abort(404)
    folder = PERBANDINGAN_DIR if lokasi == "output" else DOCS_DIR
    return send_from_directory(folder, nama, as_attachment=True)


@app.get("/admin/login")
def login():
    if session.get("admin"):
        return redirect(url_for("index"))
    return render_template("login.html", error=None)


@app.post("/admin/login")
def login_post():
    email = ((request.form.get("email") or "").strip()
             or os.getenv("ADMIN_EMAIL", ADMIN_EMAIL_BAWAAN)).strip().lower()
    password = request.form.get("password", "")
    con = db()
    if not ada_tabel(con, "users"):
        con.close()
        return render_template("login.html", error=(
            "Skema belum lengkap. Jalankan: python database/migrate.py")), 503
    izin, tunggu = batas_percobaan(con, f"login:{email}", *BATAS_LOGIN_EMAIL)
    if izin:
        izin, tunggu = batas_percobaan(con, f"login-ip:{ip_klien()}", *BATAS_LOGIN_IP)
    if not izin:
        con.close()
        resp = make_response(render_template(
            "login.html", error="Terlalu banyak percobaan. Coba lagi beberapa menit lagi."), 429)
        resp.headers["Retry-After"] = str(tunggu)
        return resp
    if not con.execute("SELECT 1 FROM users WHERE role='admin' LIMIT 1").fetchone():
        pastikan_admin(con)
    status, user = verifikasi(con, email, password)
    if status == STATUS_OK and user["role"] == "admin":
        hapus_percobaan(con, f"login:{email}")
        con.close()
        session["admin"] = {"id": user["id"], "email": user["email"],
                            "username": user["username"]}
        return redirect(url_for("index"))
    con.close()
    pesan = {
        STATUS_NONAKTIF: "Akun ini dinonaktifkan.",
        STATUS_PENGGUNAAN_ULTANG: "Sesi terdeteksi dipakai ulang.",
    }.get(status, "Email atau kata sandi salah.")
    return render_template("login.html", error=pesan), 401


@app.get("/admin/logout")
def logout():
    session.clear()
    return redirect(url_for("landing"))


def render_admin(error=None, isian=None, status=200):
    """Render formulir properti lama saat input ditolak."""
    con = db()
    rows = con.execute(
        "SELECT * FROM properti ORDER BY id DESC LIMIT 100").fetchall()
    stats = ringkasan_dataset(con)
    cities = city_options(con)
    con.close()
    return render_template("admin.html", rows=rows, cities=cities,
                           count=stats["total"], stats=stats,
                           error=error, isian=isian or {}), status


@app.get("/admin")
@login_required
def index():
    return render_dashboard(ADMIN_DEPS)


@app.post("/properti")
@login_required
def create():
    # Dua pemakai: formulir panel (form-encoded) dan pemanggil API (JSON). Penolakan
    # harus berbeda bentuk: manusia perlu halaman dengan banner, program perlu JSON.
    dari_form = bool(request.form)
    data = request.form.to_dict() if dari_form else (request.get_json(silent=True) or {})

    def gagal(pesan, status=400):
        if dari_form:
            return render_admin(error=pesan, isian=data, status=status)
        return jsonify({"error": pesan}), status

    miss = required_fields(data)
    if miss:
        return gagal(f"Kolom wajib belum diisi: {', '.join(miss)}.")
    nilai, galat = validasi_latih(data)
    if galat:
        return gagal(galat)
    harga = nilai["harga"]
    con = db()
    cid = city_id_for(con, data["lokasi"])
    if cid is None:
        if dari_form:
            con.close()
            return gagal(f"Kota \"{data.get('lokasi')}\" tidak didukung. "
                         f"Pilih salah satu dari daftar.")
        supported = ", ".join(city_options(con))
        con.close()
        return jsonify({"error": "kota tidak didukung", "didukung": supported}), 400
    nama_kota = con.execute(
        "SELECT nama FROM cities WHERE id=?", (cid,)).fetchone()["nama"]
    # kategori per-sentile: bandingkan harga dengan median kota kanonik
    med = con.execute(
        "SELECT harga FROM properti WHERE city_id=?", (cid,)).fetchall()
    kategori = data.get("kategori_harga")
    if not kategori:
        vals = sorted(r[0] for r in med)
        if vals:
            mid = len(vals) // 2
            m = vals[mid] if len(vals) % 2 else (vals[mid - 1] + vals[mid]) / 2
            kategori = "Mahal" if harga >= m else "Murah"
        else:
            kategori = None
    con.execute(
        "INSERT INTO properti (sumber, lokasi, city_id, luas_m2, luas_bangunan, jumlah_kamar,"
        " jumlah_kamar_mandi, harga, kategori_harga) VALUES (?,?,?,?,?,?,?,?,?)",
        ("manual-web", nama_kota, cid, nilai["luas_m2"], nilai["luas_bangunan"],
         nilai["jumlah_kamar"], nilai["jumlah_kamar_mandi"], harga, kategori))
    con.commit()
    con.close()
    return redirect(url_for("index"))


@app.put("/api/properti/<int:pid>")
@login_required
def update(pid):
    data = request.get_json(silent=True) or {}
    fields = [k for k in ("lokasi", "luas_m2", "luas_bangunan", "jumlah_kamar",
              "jumlah_kamar_mandi", "harga", "kategori_harga")
              if k in data]
    if not fields:
        return jsonify({"error": "tidak ada field"}), 400
    con = db()
    baris = con.execute("SELECT * FROM properti WHERE id=?", (pid,)).fetchone()
    if baris is None:
        con.close()
        return jsonify({"error": "data tidak ditemukan"}), 404
    # Validasi keadaan akhir: kolom yang tidak dikirim diisi nilai lama, supaya batas
    # antar-kolom (harga per m2) tetap diperiksa dan baris tidak pernah masuk keadaan
    # tidak sah. Tanpa ini string mentah dari klien bisa masuk kolom REAL.
    nilai, galat = validasi_latih({**dict(baris), **data})
    if galat:
        con.close()
        return jsonify({"error": galat}), 400
    if "lokasi" in data:
        cid = city_id_for(con, data["lokasi"])
        kota = con.execute(
            "SELECT nama FROM cities WHERE id=?", (cid,)).fetchone() if cid else None
        if cid is None or kota is None:
            con.close()
            return jsonify({"error": "kota tidak didukung"}), 400
        data["lokasi"] = kota["nama"]
        data["city_id"] = cid
        if "city_id" not in fields:
            fields.append("city_id")
    for k in ("luas_m2", "luas_bangunan", "harga", "jumlah_kamar",
              "jumlah_kamar_mandi"):
        if k in fields:
            data[k] = nilai[k]
    sets = ", ".join(f"{f}=?" for f in fields)
    vals = [data[f] for f in fields] + [pid]
    con.execute(f"UPDATE properti SET {sets} WHERE id=?", vals)
    con.commit()
    con.close()
    return jsonify({"updated": pid})


@app.post("/properti/<int:pid>/delete")
@login_required
def delete_form(pid):
    con = db()
    con.execute("DELETE FROM properti WHERE id=?", (pid,))
    con.commit()
    con.close()
    return redirect(url_for("index"))


@app.delete("/api/properti/<int:pid>")
@login_required
def delete_api(pid):
    con = db()
    con.execute("DELETE FROM properti WHERE id=?", (pid,))
    con.commit()
    con.close()
    return jsonify({"deleted": pid})


@app.get("/api/properti")
@login_required
def list_json():
    con = db()
    rows = [dict(r) for r in con.execute(
        "SELECT * FROM properti ORDER BY id DESC LIMIT 500").fetchall()]
    con.close()
    return jsonify(rows)


# ------------------------------------------------- kelola akun (khusus admin, JSON)

@app.get("/api/users")
@admin_required
def users_list():
    try:
        limit = int(request.args.get("limit", 50))
        offset = int(request.args.get("offset", 0))
    except ValueError:
        return jsonify({"error": "limit/offset harus angka"}), 400
    limit, offset = min(max(limit, 1), 200), max(offset, 0)
    q = (request.args.get("q") or "").strip()
    where, params = "", []
    if q:
        where = " WHERE u.username LIKE ? OR u.email LIKE ?"
        params = [f"%{q}%", f"%{q}%"]
    con = db()
    total = con.execute(f"SELECT COUNT(*) c FROM users u{where}", params).fetchone()["c"]
    rows = [dict(r) for r in con.execute(
        "SELECT u.id, u.username, u.email, u.role, u.is_active, u.created_at,"
        " u.last_login_at, (SELECT COUNT(*) FROM refresh_tokens r WHERE r.user_id=u.id"
        "  AND r.revoked_at IS NULL AND r.expires_at > datetime('now')) sesi_aktif"
        f" FROM users u{where} ORDER BY u.id LIMIT ? OFFSET ?",
        [*params, limit, offset]).fetchall()]
    con.close()
    return jsonify({"total": total, "limit": limit, "offset": offset, "items": rows})


@app.patch("/api/users/<int:uid>")
@admin_required
def users_update(uid):
    """Satu-satunya perubahan lewat API: aktif/nonaktif. Nonaktif = sesi ikut dicabut."""
    p = payload()
    if "is_active" not in p or not isinstance(p.get("is_active"), bool):
        return jsonify({"error": "is_active wajib boolean"}), 400
    nilai = p["is_active"]
    con = db()
    user = con.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()
    if user is None:
        con.close()
        return jsonify({"error": "akun tidak ditemukan"}), 404
    if not nilai:
        if uid == id_admin():
            con.close()
            return jsonify({"error": "tidak bisa menonaktifkan akun sendiri"}), 409
        if user["role"] == "admin":
            aktif = con.execute("SELECT COUNT(*) c FROM users WHERE role='admin'"
                                " AND is_active=1").fetchone()["c"]
            if aktif <= 1:
                con.close()
                return (jsonify({"error": "tidak bisa menonaktifkan admin aktif terakhir"}), 409)
    con.execute("UPDATE users SET is_active=? WHERE id=?", (1 if nilai else 0, uid))
    con.commit()
    if not nilai:
        cabut_sesi(con, user_id=uid)
    con.close()
    return jsonify({"id": uid, "is_active": nilai})


@app.post("/api/users/<int:uid>/reset-password")
@admin_required
def users_reset_password(uid):
    """Reset tanpa email: admin menerima sandi sementara sekali ini lalu menyampaikannya
    lewat kanal aman. Semua sesi akun dicabut (aturan ganti sandi)."""
    con = db()
    user = con.execute("SELECT * FROM users WHERE id=?", (uid,)).fetchone()
    if user is None:
        con.close()
        return jsonify({"error": "akun tidak ditemukan"}), 404
    sementara = secrets.token_urlsafe(9)
    ganti_sandi(con, user["email"], sementara)
    con.close()
    return jsonify({"id": uid, "password_sementara": sementara,
                    "catatan": "sandi ini hanya ditampilkan sekali; semua sesi akun dicabut"})


# ------------------------------------------------- API auth JWT hybrid (Fase 2)
# Kontrak: docs/RENCANA-EKSEKUSI.md §4. Register tidak langsung membuka sesi:
# kode 6 digit dikirim ke email, lalu /auth/verify-email menerbitkan token.

@app.post("/auth/register")
def auth_register():
    """Daftar akun + kirim kode verifikasi. Belum membuka sesi sampai email
    dikonfirmasi lewat /auth/verify-email."""
    p = payload()
    sandi = p.get("password", "")
    con = db()
    batas = kena_batas(con, f"daftar-ip:{ip_klien()}", BATAS_DAFTAR_IP,
                       "terlalu banyak pendaftaran dari jaringan ini")
    if batas:
        con.close()
        return batas
    try:
        user = buat_user(con, p.get("username"), p.get("email"), sandi,
                         email_verified=False)
    except ValueError as e:
        con.close()
        return jsonify({"error": str(e)}), 400
    try:
        kode = buat_kode_email(con, user["email"], PURPOSE_DAFTAR, ip_klien())
        kirim_kode_email(user["email"], kode, PURPOSE_DAFTAR)
    except MailError:
        # Jangan tinggalkan akun setengah jadi yang menghalangi percobaan ulang.
        con.execute("DELETE FROM users WHERE id=? AND email_verified_at IS NULL",
                    (user["id"],))
        con.execute("DELETE FROM kode_email WHERE email=? AND purpose=?",
                    (user["email"], PURPOSE_DAFTAR))
        con.commit()
        con.close()
        return jsonify({"error": "Email verifikasi gagal dikirim. "
                                 "Periksa konfigurasi email server."}), 503
    con.close()
    return jsonify({
        "status": "verifikasi_dikirim",
        "email": user["email"],
        "pesan": "Kode verifikasi sudah dikirim ke email Anda.",
    }), 201


@app.post("/auth/verify-email")
def auth_verify_email():
    """Verifikasi kode pendaftaran lalu buka sesi."""
    p = payload()
    email = (p.get("email") or "").strip().lower()
    kode = (p.get("kode") or "").strip()
    con = db()
    batas = (kena_batas(con, f"verif-email:{email}", BATAS_VERIFIKASI_EMAIL,
                        "terlalu banyak percobaan verifikasi; coba lagi nanti")
             or kena_batas(con, f"verif-ip:{ip_klien()}", BATAS_VERIFIKASI_IP,
                           "terlalu banyak percobaan verifikasi dari jaringan ini"))
    if batas:
        con.close()
        return batas
    user = ambil_user(con, email=email) if email else None
    if user is None:
        con.close()
        return jsonify({"error": "kode verifikasi tidak sah"}), 400
    if user["email_verified_at"]:
        con.close()
        return jsonify({"error": "email sudah terverifikasi; silakan masuk"}), 400
    status, sisa = cek_kode_email(con, email, PURPOSE_DAFTAR, kode)
    if status != KODE_OK:
        con.close()
        pesan = {
            KODE_TERLALU_BANYAK: "terlalu banyak percobaan; minta kode baru",
            KODE_KEDALUARSA: "kode sudah kedaluwarsa; minta kode baru",
            KODE_SALAH: f"kode salah; sisa {sisa} percobaan",
            KODE_TIDAK_ADA: "kode tidak ditemukan; minta kode baru",
        }.get(status, "kode verifikasi tidak sah")
        return jsonify({"error": pesan}), 400
    if not user["is_active"]:
        con.close()
        return jsonify({"error": "akun dinonaktifkan"}), 403
    user = tandai_email_terverifikasi(con, user["id"])
    data = buka_sesi(con, user, *sinyal_perangkat())
    con.close()
    return jsonify(data)


def _validasi_email(email):
    return bool(email and RE_EMAIL.fullmatch(email))


@app.post("/auth/resend-code")
def auth_resend_code():
    """Kirim ulang kode verifikasi pendaftaran atau reset sandi.

    Respons selalu generik agar tidak membocorkan email mana yang terdaftar.
    """
    p = payload()
    email = (p.get("email") or "").strip().lower()
    purpose = (p.get("purpose") or PURPOSE_DAFTAR).strip()
    if purpose not in PURPOSE_KODE:
        return jsonify({"error": "purpose tidak dikenal"}), 400
    if not _validasi_email(email):
        return jsonify({"error": "format email tidak sah"}), 400
    con = db()
    batas = (kena_batas(con, f"kirim-kode:{email}", BATAS_KIRIM_KODE_EMAIL,
                        "terlalu banyak permintaan kode; coba lagi nanti")
             or kena_batas(con, f"kirim-kode-ip:{ip_klien()}", BATAS_KIRIM_KODE_IP,
                           "terlalu banyak permintaan kode dari jaringan ini")
             or kena_batas(con, f"jeda-kirim:{email}:{purpose}", (1, 60),
                           "tunggu sebentar sebelum meminta kode lagi"))
    if batas:
        con.close()
        return batas
    user = ambil_user(con, email=email)
    boleh = user is not None and (
        (purpose == PURPOSE_DAFTAR and not user["email_verified_at"])
        or (purpose == PURPOSE_LUPA_SANDI and user["email_verified_at"]))
    if boleh:
        try:
            kode = buat_kode_email(con, email, purpose, ip_klien())
            kirim_kode_email(email, kode, purpose)
        except MailError:
            app.logger.warning("Pengiriman kode email gagal untuk %s", email)
    con.close()
    return jsonify({"status": "dikirim_jika_terdaftar"})


@app.post("/auth/forgot-password")
def auth_forgot_password():
    """Minta kode reset. Selalu 200 generik, baik email terdaftar maupun tidak."""
    p = payload()
    email = (p.get("email") or "").strip().lower()
    if not _validasi_email(email):
        return jsonify({"error": "format email tidak sah"}), 400
    con = db()
    batas = (kena_batas(con, f"lupa:{email}", BATAS_LUPA_EMAIL,
                        "terlalu banyak permintaan reset; coba lagi nanti")
             or kena_batas(con, f"lupa-ip:{ip_klien()}", BATAS_LUPA_IP,
                           "terlalu banyak permintaan reset dari jaringan ini")
             or kena_batas(con, f"jeda-lupa:{email}", (1, 60),
                           "tunggu sebentar sebelum meminta kode lagi"))
    if batas:
        con.close()
        return batas
    user = ambil_user(con, email=email)
    if user is not None and user["email_verified_at"] and user["is_active"]:
        try:
            kode = buat_kode_email(con, email, PURPOSE_LUPA_SANDI, ip_klien())
            kirim_kode_email(email, kode, PURPOSE_LUPA_SANDI)
        except MailError:
            app.logger.warning("Pengiriman kode reset gagal untuk %s", email)
    con.close()
    return jsonify({"status": "dikirim_jika_terdaftar",
                    "pesan": "Jika email terdaftar, kode reset sudah dikirim."})


@app.post("/auth/reset-password")
def auth_reset_password():
    """Reset sandi dengan kode email. Semua sesi perangkat dicabut."""
    p = payload()
    email = (p.get("email") or "").strip().lower()
    kode = (p.get("kode") or "").strip()
    sandi_baru = p.get("password_baru", "")
    if not _validasi_email(email):
        return jsonify({"error": "format email tidak sah"}), 400
    con = db()
    batas = (kena_batas(con, f"reset:{email}", BATAS_VERIFIKASI_EMAIL,
                        "terlalu banyak percobaan reset; coba lagi nanti")
             or kena_batas(con, f"reset-ip:{ip_klien()}", BATAS_VERIFIKASI_IP,
                           "terlalu banyak percobaan reset dari jaringan ini"))
    if batas:
        con.close()
        return batas
    status, sisa = cek_kode_email(con, email, PURPOSE_LUPA_SANDI, kode)
    if status != KODE_OK:
        con.close()
        pesan = {
            KODE_TERLALU_BANYAK: "terlalu banyak percobaan; minta kode baru",
            KODE_KEDALUARSA: "kode sudah kedaluwarsa; minta kode baru",
            KODE_SALAH: f"kode salah; sisa {sisa} percobaan",
            KODE_TIDAK_ADA: "kode tidak sah atau sudah dipakai",
        }.get(status, "kode tidak sah")
        return jsonify({"error": pesan}), 400
    try:
        ganti_sandi(con, email, sandi_baru)
    except ValueError as e:
        con.close()
        return jsonify({"error": str(e)}), 400
    con.close()
    return jsonify({"status": "ok",
                    "catatan": "sandi diganti; semua sesi perangkat dicabut"})


@app.post("/auth/google")
def auth_google():
    """Tukar Google ID token menjadi sesi RumahPoint."""
    con = db()
    batas = kena_batas(con, f"google-ip:{ip_klien()}", BATAS_GOOGLE_IP,
                       "terlalu banyak percobaan masuk Google")
    if batas:
        con.close()
        return batas
    try:
        info = verifikasi_id_token((payload().get("id_token") or "").strip())
    except GoogleAuthConfigError as e:
        con.close()
        return jsonify({"error": str(e)}), 503
    except GoogleAuthError as e:
        con.close()
        return jsonify({"error": str(e)}), 401
    email = info["email"].strip().lower()
    sub = info["sub"]
    user = cari_user_google(con, sub)
    if user is None:
        user = ambil_user(con, email=email)
        if user is not None:
            if user["role"] == "admin":
                con.close()
                return jsonify({"error": "akun admin harus masuk dengan sandi"}), 409
            if user["google_sub"] and user["google_sub"] != sub:
                con.close()
                return jsonify({"error": "email sudah terhubung ke akun Google lain"}), 409
            user = tautkan_google(con, user["id"], sub)
            if not user["email_verified_at"]:
                user = tandai_email_terverifikasi(con, user["id"])
        else:
            try:
                user = buat_user_google(
                    con, sub, email, info.get("name") or info.get("given_name"))
            except ValueError as e:
                con.close()
                return jsonify({"error": str(e)}), 400
    if not user["is_active"]:
        con.close()
        return jsonify({"error": "akun dinonaktifkan"}), 403
    data = buka_sesi(con, user, *sinyal_perangkat())
    con.close()
    return jsonify(data)


@app.post("/auth/login")
def auth_login():
    p = payload()
    email = (p.get("email") or "").strip().lower()
    con = db()
    batas = (kena_batas(con, f"login:{email}", BATAS_LOGIN_EMAIL,
                        "terlalu banyak percobaan masuk; coba lagi nanti")
             or kena_batas(con, f"login-ip:{ip_klien()}", BATAS_LOGIN_IP,
                           "terlalu banyak percobaan masuk dari jaringan ini"))
    if batas:
        con.close()
        return batas
    status, data = masuk(con, email, p.get("password", ""), *sinyal_perangkat())
    if status == STATUS_OK:
        hapus_percobaan(con, f"login:{email}")
    con.close()
    if status == STATUS_OK:
        return jsonify(data)
    if status == STATUS_BELUM_VERIFIKASI:
        return jsonify({"error": "email belum diverifikasi",
                        "code": "email_belum_diverifikasi",
                        "email": email}), 403
    if status == STATUS_NONAKTIF:
        return jsonify({"error": "akun dinonaktifkan"}), 403
    return jsonify({"error": "email atau kata sandi salah"}), 401


@app.post("/auth/refresh")
def auth_refresh():
    con = db()
    batas = kena_batas(con, f"refresh-ip:{ip_klien()}", BATAS_REFRESH_IP,
                       "terlalu banyak rotasi token dari jaringan ini")
    if batas:
        con.close()
        return batas
    status, data = tukar_refresh_token(con, payload().get("refresh_token"),
                                       *sinyal_perangkat())
    con.close()
    if status == STATUS_OK:
        return jsonify(data)
    pesan = {
        STATUS_PENGGUNAAN_ULTANG: ("refresh token dipakai ulang - seluruh sesi "
                                   "perangkat ini dicabut, masuk lagi"),
        STATUS_DAUR_ULANG: "sesi kedaluarsa, masuk lagi",
        STATUS_NONAKTIF: "akun dinonaktifkan",
    }.get(status, "refresh token tidak dikenal")
    return jsonify({"error": pesan}), 401


@app.post("/auth/logout")
def auth_logout():
    """Idempoten: token tak dikenal pun dibalas 204, klien tetap lanjut ke Login."""
    con = db()
    kedaluarsa_refresh(con, payload().get("refresh_token"))
    con.close()
    return "", 204


@app.post("/auth/change-password")
@user_required
def auth_change_password():
    """Ganti sandi dengan verifikasi sandi lama; semua sesi dicabut (kebijakan ganti sandi)."""
    p = payload()
    lama, baru = p.get("password_lama", ""), p.get("password_baru", "")
    if not lama or not baru:
        return jsonify({"error": "password_lama dan password_baru wajib"}), 400
    uid = id_aktif()
    con = db()
    if not sandi_benar(con, uid, lama):
        con.close()
        return jsonify({"error": "kata sandi lama salah"}), 401
    try:
        ganti_sandi(con, ambil_user(con, user_id=uid)["email"], baru)
    except ValueError as e:
        con.close()
        return jsonify({"error": str(e)}), 400
    con.close()
    return jsonify({"status": "ok",
                    "catatan": "semua sesi perangkat dicabut; masuk lagi dengan sandi baru"})


@app.patch("/auth/profile")
@user_required
def auth_profile_update():
    """Ubah username milik akun aktif dan terbitkan access token baru."""
    p = payload()
    raw = p.get("username") if isinstance(p, dict) else None
    con = db()
    try:
        data = ubah_username(con, id_aktif(), raw)
        return jsonify(data)
    except ValueError as exc:
        return jsonify({"error": str(exc)}), 400
    except sqlite3.IntegrityError:
        return jsonify({"error": "username sudah terdaftar"}), 409
    except LookupError as exc:
        return jsonify({"error": str(exc)}), 401
    finally:
        con.close()


@app.get("/auth/sessions")
@user_required
def auth_sessions():
    """Daftar sesi perangkat aktif. `sesi_ini` butuh ?family_id= dari respons login."""
    family_ini = request.args.get("family_id")
    con = db()
    items = []
    for r in daftar_sesi(con, id_aktif()):
        d = dict(r)
        d["sesi_ini"] = bool(family_ini) and r["family_id"] == family_ini
        d["sinyal_berubah"] = (
            (r["user_agent_terakhir"] or "") != (r["user_agent"] or "")
            or (r["ip_terakhir"] or "") != (r["ip_hint"] or ""))
        items.append(d)
    con.close()
    return jsonify({"total": len(items), "items": items})


@app.delete("/auth/sessions")
@user_required
def auth_sessions_revoke_lain():
    """Cabut semua sesi; kirim ?kecuali_family=... untuk mempertahankan sesi ini."""
    con = db()
    n = cabut_sesi_lain(con, id_aktif(), request.args.get("kecuali_family"))
    con.close()
    return jsonify({"dicabut": n})


@app.delete("/auth/sessions/<int:sesi_id>")
@user_required
def auth_session_revoke(sesi_id):
    con = db()
    ok = cabut_sesi_id(con, id_aktif(), sesi_id)
    con.close()
    if not ok:
        return jsonify({"error": "sesi tidak ditemukan"}), 404
    return "", 204


@app.post("/account/sync")
@user_required
def account_sync():
    if request.content_length is not None and request.content_length > 4_000_000:
        return jsonify({"error": "payload sinkronisasi terlalu besar"}), 413
    con = db()
    try:
        result = synchronize(con, id_aktif(), request.get_json(silent=True))
        return jsonify(result)
    except (ValueError, TypeError) as exc:
        con.rollback()
        return jsonify({"error": str(exc)}), 400
    finally:
        con.close()


# ------------------------------------------------- riwayat prediksi per user
# Server-authoritative (mobile cuma pegang cache). Tidak ada `user_id` di URL atau
# payload: filter selalu dari klaim token, supaya user tidak bisa membaca riwayat orang lain.

@app.get("/history")
@user_required
def history_list():
    try:
        limit = int(request.args.get("limit", 50))
        offset = int(request.args.get("offset", 0))
    except ValueError:
        return jsonify({"error": "limit/offset harus angka"}), 400
    limit, offset = min(max(limit, 1), 200), max(offset, 0)
    con = db()
    items = [dict(r) for r in con.execute(
        "SELECT h.*, c.provinsi FROM history h LEFT JOIN cities c ON c.id=h.city_id"
        " WHERE h.user_id=? ORDER BY h.created_at DESC, h.id DESC LIMIT ? OFFSET ?",
        (id_aktif(), limit, offset)).fetchall()]
    total = con.execute("SELECT COUNT(*) c FROM history WHERE user_id=?",
                        (id_aktif(),)).fetchone()["c"]
    con.close()
    return jsonify({"total": total, "limit": limit, "offset": offset, "items": items})


@app.post("/history")
@user_required
def history_create():
    p = payload()
    lokasi = (p.get("lokasi") or "").strip()
    try:
        luas_m2 = num(p, "luas_m2")
        # cloud_ml membalas `estimasi_harga_rupiah`; kolom tabelnya `estimasi_harga`.
        estimasi = num(p, "estimasi_harga")
        if estimasi is None:
            estimasi = num(p, "estimasi_harga_rupiah")
        luas_bangunan = num(p, "luas_bangunan")
        jumlah_kamar = num(p, "jumlah_kamar")
        jumlah_kamar_mandi = num(p, "jumlah_kamar_mandi")
        usia = num(p, "usia_bangunan")
    except ValueError as e:
        return jsonify({"error": str(e)}), 400
    hilang = [k for k, v in (("lokasi", lokasi), ("luas_m2", luas_m2),
                            ("estimasi_harga", estimasi)) if v in (None, "")]
    if hilang:
        return jsonify({"error": "field hilang", "missing": hilang}), 400
    if luas_m2 <= 0 or estimasi <= 0:
        return jsonify({"error": "luas_m2 dan estimasi_harga harus positif"}), 400
    kategori = p.get("kategori_harga") or p.get("kategori")
    if kategori not in ("Murah", "Mahal"):
        kategori = None
    sumber = (p.get("sumber") or "prediksi").strip().lower()
    if sumber not in ("prediksi", "budget"):
        return jsonify({"error": "sumber harus 'prediksi' atau 'budget'"}), 400
    budget = num_pas(p, "budget") if sumber == "budget" else None
    if budget is not None and budget <= 0:
        return jsonify({"error": "budget harus positif"}), 400
    confidence = num_pas(p, "confidence")
    if confidence is not None:
        confidence = min(max(confidence, 0.0), 1.0)
    con = db()
    try:
        cur = con.execute(
            "INSERT INTO history (user_id, city_id, lokasi, luas_m2, luas_bangunan,"
            " jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, estimasi_harga,"
            " rentang_bawah, rentang_atas, kategori_harga, confidence, sumber, budget)"
            " VALUES (?,?,?,?,?,?,?,?,?,?,?,?,?,?,?)",
            (id_aktif(), city_id_for(con, lokasi), lokasi, luas_m2, luas_bangunan,
             jumlah_kamar, jumlah_kamar_mandi, usia, estimasi,
             num_pas(p, "rentang_bawah"), num_pas(p, "rentang_atas"),
             kategori, confidence, sumber, budget))
        con.commit()
    except sqlite3.IntegrityError as e:
        con.close()
        return jsonify({"error": f"data ditolak skema: {e}"}), 400
    baris = con.execute(
        "SELECT h.*, c.provinsi FROM history h LEFT JOIN cities c ON c.id=h.city_id"
        " WHERE h.id=?", (cur.lastrowid,)).fetchone()
    con.close()
    return jsonify(dict(baris)), 201


@app.delete("/history/<int:hid>")
@user_required
def history_delete(hid):
    con = db()
    row = con.execute("SELECT client_id FROM history WHERE id=? AND user_id=?", (hid, id_aktif())).fetchone()
    if row and row["client_id"]:
        put_record(con, id_aktif(), "history", row["client_id"], None, True)
    cur = con.execute("DELETE FROM history WHERE id=? AND user_id=?",
                      (hid, id_aktif()))
    con.commit()
    terhapus = cur.rowcount
    con.close()
    if not terhapus:
        return jsonify({"error": "riwayat tidak ditemukan"}), 404
    return "", 204


@app.get("/stats")
@admin_required
def stats():
    """Agregat untuk panel admin: kondisi dataset + pemakaian prediksi (read-only)."""
    con = db()
    dataset = ringkasan_dataset(con)
    akun = con.execute(
        "SELECT COUNT(*) total, COALESCE(SUM(role='admin'),0) admin,"
        " COALESCE(SUM(is_active=0),0) nonaktif FROM users").fetchone()
    sesi = con.execute(
        "SELECT COUNT(*) c FROM refresh_tokens WHERE revoked_at IS NULL"
        " AND expires_at > datetime('now')").fetchone()["c"]
    sinyal_berubah = con.execute(
        "SELECT COUNT(*) c FROM refresh_tokens WHERE revoked_at IS NULL"
        " AND expires_at > datetime('now')"
        " AND (COALESCE(user_agent_terakhir,'') <> COALESCE(user_agent,'')"
        " OR COALESCE(ip_terakhir,'') <> COALESCE(ip_hint,''))").fetchone()["c"]
    prediksi = con.execute(
        "SELECT COUNT(*) total, COUNT(DISTINCT user_id) pengguna,"
        " MIN(created_at) pertama, MAX(created_at) terakhir FROM history").fetchone()
    kota = [dict(r) for r in con.execute(
        "SELECT c.nama, c.provinsi, COUNT(p.id) baris FROM cities c"
        " LEFT JOIN properti p ON p.city_id=c.id"
        " WHERE c.status='aktif' GROUP BY c.id ORDER BY baris DESC, c.nama LIMIT 10"
    ).fetchall()]
    riwayat_kota = [dict(r) for r in con.execute(
        "SELECT lokasi, COUNT(*) jumlah FROM history GROUP BY lokasi"
        " ORDER BY jumlah DESC, lokasi LIMIT 10").fetchall()]
    per_bulan = [dict(r) for r in con.execute(
        "SELECT substr(created_at,1,7) bulan, COUNT(*) jumlah,"
        " COUNT(DISTINCT user_id) pengguna FROM history GROUP BY 1"
        " ORDER BY 1 DESC LIMIT 12").fetchall()]
    kategori = [dict(r) for r in con.execute(
        "SELECT COALESCE(kategori_harga,'(belum ada)') kategori, COUNT(*) jumlah"
        " FROM history GROUP BY 1 ORDER BY jumlah DESC").fetchall()]
    con.close()
    return jsonify({
        "dataset": dict(dataset),
        "akun": dict(akun),
        "sesi_aktif": sesi,
        "sesi_sinyal_berubah": sinyal_berubah,
        "prediksi": dict(prediksi),
        "dataset_kota_teratas": kota,
        "riwayat_kota_teratas": riwayat_kota,
        "riwayat_per_bulan": per_bulan,
        "riwayat_kategori": kategori,
    })


ADMIN_DEPS = {
    "db": db,
    "login_required": login_required,
    "admin_required": admin_required,
    "id_admin": id_admin,
    "city_options": city_options,
    "city_id_for": city_id_for,
    "kategori_dari_median": kategori_dari_median,
    "ringkasan_dataset": ringkasan_dataset,
    "load_dokumentasi": load_dok,
    "validasi_latih": validasi_latih,
    "ROOT": AKAR,
}
app.register_blueprint(create_admin_blueprint(ADMIN_DEPS))


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8080")), debug=False)

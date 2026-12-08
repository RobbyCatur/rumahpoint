"""Kerangka Blueprint Panel Admin Rumah Point.

Seluruh akses database, decorator otorisasi, dan konfigurasi disuntikkan melalui
parameter `deps` agar test (`monkeypatch.setattr(webapp, "DB", ...)`) dan
mode WSGI tetap konsisten tanpa impor sirkular atau snapshot nilai lama.
"""
import json
import math
import os
import sqlite3

from flask import Blueprint, render_template


def paginasi_params(args, default_limit=25, max_limit=100):
    """Urai parameter `page` & `limit` menjadi `(page, limit, offset)` yang aman."""
    try:
        page = int(args.get("page", 1))
    except (TypeError, ValueError):
        page = 1
    try:
        limit = int(args.get("limit", default_limit))
    except (TypeError, ValueError):
        limit = default_limit
    page = max(page, 1)
    limit = min(max(limit, 1), max_limit)
    offset = (page - 1) * limit
    return page, limit, offset


def total_halaman(total, limit):
    """Hitung jumlah halaman minimal 1 untuk paginasi tabel."""
    if not total or total <= 0:
        return 1
    return max(1, math.ceil(total / max(limit, 1)))


def muat_metrics_json(root_dir):
    """Baca `ml/metrics.json` secara aman; kembalikan None bila belum ada/rusak."""
    path = os.path.join(root_dir, "ml", "metrics.json")
    if not os.path.exists(path):
        return None
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except (OSError, json.JSONDecodeError):
        return None


def ringkasan_metrics(metrics):
    """Susun ringkasan metrik regresi, klasifikasi, dan tabel per-kota."""
    if not isinstance(metrics, dict):
        return None
    rf = metrics.get("regression_randomforest") or {}
    lin = metrics.get("regression_baseline_linreg") or {}
    cls = metrics.get("classification_kategori") or {}
    by_city_raw = metrics.get("regression_by_city") or {}
    by_city = [
        {
            "kota": nama,
            "n": info.get("n", 0),
            "mae_rupiah": info.get("mae_rupiah"),
            "r2": info.get("r2"),
        }
        for nama, info in by_city_raw.items()
        if isinstance(info, dict)
    ]
    by_city.sort(key=lambda item: (-(item["n"] or 0), item["kota"]))
    return {
        "random_forest": rf,
        "baseline_linreg": lin,
        "klasifikasi": cls,
        "per_kota": by_city,
        "jumlah_kota": len(by_city),
    }


BULAN_PENDEK = (
    "Jan", "Feb", "Mar", "Apr", "Mei", "Jun",
    "Jul", "Agu", "Sep", "Okt", "Nov", "Des",
)


def _distribusi_kategori(murah: int, mahal: int) -> dict:
    """Hitung jumlah dan persentase Murah vs Mahal secara aman (termasuk saat kosong)."""
    murah_n = int(murah or 0)
    mahal_n = int(mahal or 0)
    total = murah_n + mahal_n
    if total <= 0:
        return {
            "murah": 0,
            "mahal": 0,
            "total": 0,
            "persen_murah": 0.0,
            "persen_mahal": 0.0,
            "rasio_murah": 0.0,
            "rasio_mahal": 0.0,
        }
    rasio_murah = murah_n / total
    rasio_mahal = mahal_n / total
    return {
        "murah": murah_n,
        "mahal": mahal_n,
        "total": total,
        "persen_murah": round(rasio_murah * 100, 1),
        "persen_mahal": round(rasio_mahal * 100, 1),
        "rasio_murah": rasio_murah,
        "rasio_mahal": rasio_mahal,
    }


def _label_bulan(ym: str) -> str:
    """Ubah `YYYY-MM` menjadi label singkat `Des 26` agar rapi di sumbu X SVG."""
    if not ym or "-" not in ym:
        return str(ym or "")
    bagian = ym.split("-", 1)
    try:
        tahun = bagian[0][-2:]
        bulan_idx = int(bagian[1]) - 1
        if 0 <= bulan_idx < 12:
            return f"{BULAN_PENDEK[bulan_idx]} {tahun}"
    except ValueError:
        pass
    return ym


def _bangun_tren_svg(rows) -> dict:
    """Siapkan koordinat batang terukur untuk inline SVG column chart responsif."""
    if not rows:
        return {
            "bars": [],
            "max_jumlah": 0,
            "viewbox": "0 0 480 190",
            "baseline_y": 154,
            "mid_y": 92,
            "top_y": 30,
        }
    plot_left = 14.0
    plot_width = 452.0
    baseline_y = 154.0
    max_bar_h = 120.0
    n = len(rows)
    max_jumlah = max((int(r["jumlah"] or 0) for r in rows), default=1) or 1
    slot_w = plot_width / n
    bar_w = min(34.0, max(14.0, slot_w * 0.56))

    bars = []
    for idx, r in enumerate(rows):
        jumlah = int(r["jumlah"] or 0)
        bar_h = round((jumlah / max_jumlah) * max_bar_h, 1) if jumlah > 0 else 0.0
        if jumlah > 0 and bar_h < 4.0:
            bar_h = 4.0
        x = round(plot_left + idx * slot_w + (slot_w - bar_w) / 2.0, 1)
        y = round(baseline_y - bar_h, 1)
        cx = round(x + bar_w / 2.0, 1)
        bars.append({
            "bulan": r["bulan"],
            "label": _label_bulan(r["bulan"]),
            "jumlah": jumlah,
            "x": x,
            "y": y,
            "width": round(bar_w, 1),
            "height": bar_h,
            "cx": cx,
            "val_y": round(max(y - 6.0, 14.0), 1),
        })

    return {
        "bars": bars,
        "max_jumlah": max_jumlah,
        "viewbox": "0 0 480 190",
        "baseline_y": int(baseline_y),
        "mid_y": 94,
        "top_y": 34,
    }


def _ringkasan_kesegaran(dok, total_dataset):
    """Bandingkan jumlah baris SQLite dengan jumlah baris latih di dokumentasi.json."""
    if not isinstance(dok, dict):
        return {
            "tersedia": False,
            "baris_dilatih": None,
            "selisih": None,
            "dibuat_pada": None,
            "sinkron": False,
        }
    ringkasan_dok = dok.get("ringkasan") or {}
    provenance_dok = dok.get("provenance") or {}
    baris_raw = ringkasan_dok.get("baris_dilatih")
    if baris_raw is None:
        baris_raw = provenance_dok.get("jumlah_baris")
    try:
        baris_dilatih = int(baris_raw) if baris_raw is not None else None
    except (TypeError, ValueError):
        baris_dilatih = None

    selisih = (total_dataset - baris_dilatih) if baris_dilatih is not None else None
    return {
        "tersedia": baris_dilatih is not None,
        "baris_dilatih": baris_dilatih,
        "selisih": selisih,
        "dibuat_pada": dok.get("dibuat_pada"),
        "sinkron": selisih == 0,
    }


def kumpulkan_data_dashboard(deps: dict) -> dict:
    """Kumpulkan KPI, status kesegaran model, dan tabel ringkas untuk `/admin`."""
    con = deps["db"]()
    try:
        ds_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COUNT(DISTINCT city_id) AS kota,"
            " COALESCE(SUM(CASE WHEN kategori_harga='Murah' THEN 1 ELSE 0 END), 0) AS murah,"
            " COALESCE(SUM(CASE WHEN kategori_harga='Mahal' THEN 1 ELSE 0 END), 0) AS mahal,"
            " COALESCE(SUM(CASE WHEN sumber='manual-web' THEN 1 ELSE 0 END), 0) AS manual_web"
            " FROM properti"
        ).fetchone()
        try:
            kota_aktif = con.execute(
                "SELECT COUNT(*) AS c FROM cities WHERE status='aktif'"
            ).fetchone()["c"]
        except sqlite3.OperationalError:
            kota_aktif = 0

        dataset = dict(ds_row)
        dataset["kota_aktif"] = kota_aktif

        akun_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COALESCE(SUM(CASE WHEN role='admin' THEN 1 ELSE 0 END), 0) AS admin,"
            " COALESCE(SUM(CASE WHEN is_active=1 THEN 1 ELSE 0 END), 0) AS aktif,"
            " COALESCE(SUM(CASE WHEN is_active=0 THEN 1 ELSE 0 END), 0) AS nonaktif"
            " FROM users"
        ).fetchone()
        akun = dict(akun_row)

        sesi_aktif = con.execute(
            "SELECT COUNT(*) AS c FROM refresh_tokens"
            " WHERE revoked_at IS NULL AND expires_at > datetime('now')"
        ).fetchone()["c"]
        sesi_sinyal_berubah = con.execute(
            "SELECT COUNT(*) AS c FROM refresh_tokens"
            " WHERE revoked_at IS NULL AND expires_at > datetime('now')"
            " AND (COALESCE(user_agent_terakhir, '') <> COALESCE(user_agent, '')"
            " OR COALESCE(ip_terakhir, '') <> COALESCE(ip_hint, ''))"
        ).fetchone()["c"]
        sesi = {
            "sesi_aktif": sesi_aktif,
            "sesi_sinyal_berubah": sesi_sinyal_berubah,
        }

        prediksi_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COUNT(DISTINCT user_id) AS pengguna,"
            " MAX(created_at) AS terakhir,"
            " COALESCE(SUM(CASE WHEN kategori_harga='Murah' THEN 1 ELSE 0 END), 0) AS murah,"
            " COALESCE(SUM(CASE WHEN kategori_harga='Mahal' THEN 1 ELSE 0 END), 0) AS mahal"
            " FROM history"
        ).fetchone()
        prediksi = dict(prediksi_row)

        kota_dataset_rows = [
            dict(r)
            for r in con.execute(
                "SELECT COALESCE(c.nama, p.lokasi) AS lokasi,"
                " COUNT(*) AS jumlah_baris,"
                " AVG(p.harga) AS rata_harga"
                " FROM properti p"
                " LEFT JOIN cities c ON c.id = p.city_id"
                " GROUP BY COALESCE(c.nama, p.lokasi)"
                " ORDER BY jumlah_baris DESC, lokasi ASC"
                " LIMIT 8"
            ).fetchall()
        ]
        max_kota_ds = max((r["jumlah_baris"] for r in kota_dataset_rows), default=1) or 1
        for item in kota_dataset_rows:
            item["persen_lebar"] = round((item["jumlah_baris"] / max_kota_ds) * 100, 1)

        kota_prediksi_rows = [
            dict(r)
            for r in con.execute(
                "SELECT lokasi, COUNT(*) AS jumlah"
                " FROM history"
                " GROUP BY lokasi"
                " ORDER BY jumlah DESC, lokasi ASC"
                " LIMIT 8"
            ).fetchall()
        ]
        max_kota_pred = max((r["jumlah"] for r in kota_prediksi_rows), default=1) or 1
        for item in kota_prediksi_rows:
            item["persen_lebar"] = round((item["jumlah"] / max_kota_pred) * 100, 1)

        tren_bulanan_rows = con.execute(
            "SELECT bulan, jumlah FROM ("
            " SELECT strftime('%Y-%m', created_at) AS bulan, COUNT(*) AS jumlah"
            " FROM history"
            " WHERE created_at IS NOT NULL AND strftime('%Y-%m', created_at) IS NOT NULL"
            " GROUP BY bulan"
            " ORDER BY bulan DESC"
            " LIMIT 12"
            ") ORDER BY bulan ASC"
        ).fetchall()
        tren_bulanan = _bangun_tren_svg(tren_bulanan_rows)

        distribusi_kategori = {
            "dataset": _distribusi_kategori(dataset["murah"], dataset["mahal"]),
            "prediksi": _distribusi_kategori(prediksi["murah"], prediksi["mahal"]),
        }

        prediksi_terbaru = [
            dict(r)
            for r in con.execute(
                "SELECT h.id, h.lokasi, h.luas_m2, h.estimasi_harga, h.kategori_harga,"
                " h.confidence, h.created_at, u.username, u.email"
                " FROM history h LEFT JOIN users u ON u.id = h.user_id"
                " ORDER BY h.id DESC LIMIT 5"
            ).fetchall()
        ]

        pengguna_terbaru = [
            dict(r)
            for r in con.execute(
                "SELECT id, username, email, role, is_active, created_at, last_login_at"
                " FROM users ORDER BY id DESC LIMIT 5"
            ).fetchall()
        ]
    finally:
        con.close()

    dok_loader = deps.get("load_dokumentasi")
    dok = dok_loader() if dok_loader else None
    kesegaran = _ringkasan_kesegaran(dok, dataset["total"])

    return {
        "dataset": dataset,
        "akun": akun,
        "sesi": sesi,
        "prediksi": prediksi,
        "kesegaran": kesegaran,
        "top_kota_dataset": kota_dataset_rows,
        "top_kota_prediksi": kota_prediksi_rows,
        "distribusi_kategori": distribusi_kategori,
        "tren_bulanan": tren_bulanan,
        "prediksi_terbaru": prediksi_terbaru,
        "pengguna_terbaru": pengguna_terbaru,
    }


def render_dashboard(deps: dict):
    """Render halaman Dashboard Admin (`/admin`)."""
    data = kumpulkan_data_dashboard(deps)
    return render_template(
        "admin/dashboard.html",
        active_menu="dashboard",
        **data,
    )


def create_admin_blueprint(deps: dict) -> Blueprint:
    """Bangun Blueprint `admin_panel` dengan dependensi terinjeksi."""
    bp = Blueprint("admin_panel", __name__)
    bp.deps = deps  # Disimpan pada blueprint untuk rute Fase 2–4 tanpa state global.
    return bp

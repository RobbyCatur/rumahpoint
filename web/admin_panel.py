"""Kerangka Blueprint Panel Admin Rumah Point.

Seluruh akses database, decorator otorisasi, dan konfigurasi disuntikkan melalui
parameter `deps` agar test (`monkeypatch.setattr(webapp, "DB", ...)`) dan
mode WSGI tetap konsisten tanpa impor sirkular atau snapshot nilai lama.
"""
from datetime import datetime
import json
import math
import os
import re
import sqlite3
import sys
from urllib.parse import parse_qsl, urlencode, urlparse

from flask import (
    Blueprint,
    current_app,
    flash,
    redirect,
    render_template,
    request,
    session,
    url_for,
)

try:
    from database import auth as auth_mod
except ImportError:
    _akar_repo = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
    if _akar_repo not in sys.path:
        sys.path.insert(0, _akar_repo)
    from database import auth as auth_mod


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

# Segaris dengan ml/build_wilayah.py: wilayah dengan <100 baris diberi peringatan cakupan.
AMBANG_AMAN = 100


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

        kota_cakupan_row = con.execute(
            "SELECT COUNT(*) AS kota_terisi,"
            " COALESCE(SUM(CASE WHEN jumlah >= ? THEN 1 ELSE 0 END), 0) AS kota_aman"
            " FROM (SELECT COUNT(*) AS jumlah FROM properti GROUP BY COALESCE(city_id, -1)) AS per_kota",
            (AMBANG_AMAN,),
        ).fetchone()
        kualitas_ringkas = {
            "kota_terisi": int(kota_cakupan_row["kota_terisi"] or 0),
            "kota_aman": int(kota_cakupan_row["kota_aman"] or 0),
            "kota_tipis": int(kota_cakupan_row["kota_terisi"] or 0)
            - int(kota_cakupan_row["kota_aman"] or 0),
            "ambang": AMBANG_AMAN,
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
        "kualitas_ringkas": kualitas_ringkas,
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


def _parse_budget(raw_text: str):
    """Urai input budget Rupiah; kembalikan `(float | None, pesan_peringatan | None)`."""
    teks = (raw_text or "").strip()
    if not teks:
        return None, None
    bersih = re.sub(r"(?i)^rp\s*", "", teks)
    bersih = re.sub(r"[\s.,_]+", "", bersih)
    if not bersih:
        return None, f'Nominal budget "{teks}" tidak valid. Filter budget diabaikan.'
    try:
        nilai = float(bersih)
    except ValueError:
        return None, f'Nominal budget "{teks}" harus berupa angka Rupiah positif. Filter budget diabaikan.'
    if not math.isfinite(nilai) or nilai <= 0:
        return None, "Nominal budget harus lebih besar dari Rp 0. Filter budget diabaikan."
    return nilai, None


def _daftar_halaman_ringkas(halaman_aktif: int, total_pages: int):
    """Susun daftar nomor halaman ringkas dengan elipsis `None` untuk paginasi SSR."""
    if total_pages <= 7:
        return list(range(1, total_pages + 1))
    kandidat = {1, total_pages}
    for p in range(max(1, halaman_aktif - 2), min(total_pages, halaman_aktif + 2) + 1):
        kandidat.add(p)
    hasil = []
    sebelumnya = None
    for p in sorted(kandidat):
        if sebelumnya is not None and p - sebelumnya > 1:
            hasil.append(None)
        hasil.append(p)
        sebelumnya = p
    return hasil


_SQLITE_INT_MAX = 9_223_372_036_854_775_807


def _parse_query_id(q: str):
    """Urai query angka ASCII menjadi int 64-bit SQLite yang aman; None bila melampaui batas."""
    if not q or not q.isascii() or not q.isdigit():
        return None
    val = int(q)
    return val if val <= _SQLITE_INT_MAX else None


def _escape_like(text: str) -> str:
    """Escape karakter wildcard SQL LIKE agar pencarian substring tetap literal."""
    escaped = (
        text.lower()
        .replace("\\", "\\\\")
        .replace("%", "\\%")
        .replace("_", "\\_")
    )
    return f"%{escaped}%"


def _parse_page_per_page(args):
    """Urai parameter `page` (>=1) dan `per_page` (25|50|100) secara aman."""
    try:
        page = int(args.get("page", 1))
    except (TypeError, ValueError):
        page = 1
    page = max(page, 1)

    try:
        per_page = int(args.get("per_page", 25))
    except (TypeError, ValueError):
        per_page = 25
    if per_page not in (25, 50, 100):
        per_page = 25
    return page, per_page


def _parse_iso_date(raw_text: str, label: str):
    """Validasi tanggal YYYY-MM-DD; kembalikan `(tanggal | None, peringatan | None)`."""
    teks = (raw_text or "").strip()
    if not teks:
        return None, None
    if not re.fullmatch(r"\d{4}-\d{2}-\d{2}", teks):
        return (
            None,
            f'Format tanggal {label} "{teks}" tidak valid (gunakan YYYY-MM-DD). Filter tanggal diabaikan.',
        )
    try:
        datetime.strptime(teks, "%Y-%m-%d")
    except ValueError:
        return (
            None,
            f'Tanggal {label} "{teks}" tidak valid di kalender. Filter tanggal diabaikan.',
        )
    return teks, None


def _bangun_query_properti(args):
    """Parse dan sanitasi seluruh parameter filter untuk `/admin/properti`."""
    q = (args.get("q") or "").strip()
    kota = (args.get("kota") or "").strip()
    kategori = (args.get("kategori") or "").strip()
    if kategori not in ("Murah", "Mahal"):
        kategori = ""
    sumber = (args.get("sumber") or "").strip()
    if sumber not in ("manual-web", "bawaan"):
        sumber = ""

    budget_raw = (args.get("budget") or "").strip()
    budget, budget_warning = _parse_budget(budget_raw)

    toleransi_raw = (args.get("toleransi") or "").strip()
    toleransi = toleransi_raw if (budget is not None and toleransi_raw in ("10", "20", "30")) else ""

    page, per_page = _parse_page_per_page(args)

    return {
        "q": q,
        "kota": kota,
        "kategori": kategori,
        "sumber": sumber,
        "budget": budget,
        "budget_raw": budget_raw if budget is not None else "",
        "budget_warning": budget_warning,
        "toleransi": toleransi,
        "page": page,
        "per_page": per_page,
    }


def _kumpulkan_data_properti(deps: dict, args):
    """Jalankan query filter, pencarian budget + selisih, dan paginasi `properti`."""
    f = _bangun_query_properti(args)
    where = []
    params = []

    if f["q"]:
        like_pat = _escape_like(f["q"])
        qid = _parse_query_id(f["q"])
        if qid is not None:
            where.append(
                "(p.id = ? OR LOWER(p.lokasi) LIKE ? ESCAPE '\\'"
                " OR LOWER(COALESCE(c.nama, '')) LIKE ? ESCAPE '\\')"
            )
            params.extend([qid, like_pat, like_pat])
        else:
            where.append(
                "(LOWER(p.lokasi) LIKE ? ESCAPE '\\'"
                " OR LOWER(COALESCE(c.nama, '')) LIKE ? ESCAPE '\\')"
            )
            params.extend([like_pat, like_pat])

    if f["kota"]:
        where.append("(p.lokasi = ? OR c.nama = ?)")
        params.extend([f["kota"], f["kota"]])

    if f["kategori"]:
        where.append("p.kategori_harga = ?")
        params.append(f["kategori"])

    if f["sumber"] == "manual-web":
        where.append("p.sumber = ?")
        params.append("manual-web")
    elif f["sumber"] == "bawaan":
        where.append("COALESCE(p.sumber, '') <> ?")
        params.append("manual-web")

    budget = f["budget"]
    if budget is not None and f["toleransi"]:
        tol_rasio = int(f["toleransi"]) / 100.0
        where.append("p.harga BETWEEN ? AND ?")
        params.extend([budget * (1.0 - tol_rasio), budget * (1.0 + tol_rasio)])

    where_sql = (" WHERE " + " AND ".join(where)) if where else ""
    base_from = "FROM properti p LEFT JOIN cities c ON c.id = p.city_id"

    con = deps["db"]()
    try:
        cities = deps["city_options"](con)
        ringkas = con.execute(
            "SELECT COUNT(*) AS total,"
            " COALESCE(SUM(CASE WHEN sumber='manual-web' THEN 1 ELSE 0 END), 0) AS manual_web"
            " FROM properti"
        ).fetchone()
        dataset_total = int(ringkas["total"] or 0)
        dataset_manual_web = int(ringkas["manual_web"] or 0)

        if budget is not None:
            agg = con.execute(
                f"SELECT COUNT(*) AS total,"
                f" MIN(ABS(p.harga - ?)) AS selisih_terdekat,"
                f" AVG(p.harga) AS rata_harga"
                f" {base_from}{where_sql}",
                [budget, *params],
            ).fetchone()
            total_filtered = int(agg["total"] or 0)
            budget_summary = {
                "budget": budget,
                "toleransi": f["toleransi"],
                "total_cocok": total_filtered,
                "selisih_terdekat": agg["selisih_terdekat"],
                "rata_harga": agg["rata_harga"],
            }
            order_sql = "ORDER BY ABS(p.harga - ?) ASC, p.id DESC"
            order_params = [budget]
        else:
            total_filtered = int(
                con.execute(
                    f"SELECT COUNT(*) AS total {base_from}{where_sql}", params
                ).fetchone()["total"] or 0
            )
            budget_summary = None
            order_sql = "ORDER BY p.id DESC"
            order_params = []

        total_pages = total_halaman(total_filtered, f["per_page"])
        page = min(max(f["page"], 1), total_pages)
        offset = (page - 1) * f["per_page"]

        rows_raw = con.execute(
            f"SELECT p.*, c.nama AS kota_kanonik {base_from}{where_sql}"
            f" {order_sql} LIMIT ? OFFSET ?",
            [*params, *order_params, f["per_page"], offset],
        ).fetchall()
    finally:
        con.close()

    rows = []
    for r in rows_raw:
        item = dict(r)
        if budget is not None:
            harga_val = float(item["harga"])
            selisih = harga_val - budget
            selisih_persen = (selisih / budget) * 100.0
            if abs(selisih) < 1.0:
                status_budget = "pas"
            elif selisih < 0:
                status_budget = "hemat"
            else:
                status_budget = "lebih"
            item["selisih"] = selisih
            item["selisih_persen"] = selisih_persen
            item["status_budget"] = status_budget
        rows.append(item)

    start_idx = (offset + 1) if total_filtered > 0 else 0
    end_idx = min(offset + len(rows), total_filtered) if total_filtered > 0 else 0
    has_active_filter = any([
        f["q"], f["kota"], f["kategori"], f["sumber"], budget is not None,
    ])

    def page_url(target_page: int) -> str:
        query_params = {}
        if f["q"]:
            query_params["q"] = f["q"]
        if f["kota"]:
            query_params["kota"] = f["kota"]
        if f["kategori"]:
            query_params["kategori"] = f["kategori"]
        if f["sumber"]:
            query_params["sumber"] = f["sumber"]
        if budget is not None:
            query_params["budget"] = str(int(round(budget)))
            if f["toleransi"]:
                query_params["toleransi"] = f["toleransi"]
        if f["per_page"] != 25:
            query_params["per_page"] = f["per_page"]
        if target_page > 1:
            query_params["page"] = target_page
        return url_for("admin_panel.properti_list", **query_params)

    return {
        "rows": rows,
        "cities": cities,
        "filters": f,
        "budget_summary": budget_summary,
        "dataset_total": dataset_total,
        "dataset_manual_web": dataset_manual_web,
        "total_filtered": total_filtered,
        "has_active_filter": has_active_filter,
        "page": page,
        "per_page": f["per_page"],
        "total_pages": total_pages,
        "start_idx": start_idx,
        "end_idx": end_idx,
        "page_numbers": _daftar_halaman_ringkas(page, total_pages),
        "page_url": page_url,
        "open_tambah_modal": args.get("aksi") == "tambah",
    }


def _safe_properti_next(raw_next: str) -> str:
    """Validasi URL redirect agar tetap di `/admin/properti` dan bebas open-redirect."""
    target = (raw_next or "").strip()
    fallback = url_for("admin_panel.properti_list")
    if not target or target.startswith("//") or "\\" in target:
        return fallback
    parsed = urlparse(target)
    if parsed.scheme or parsed.netloc or parsed.path != "/admin/properti":
        return fallback
    params = [
        (k, v)
        for k, v in parse_qsl(parsed.query, keep_blank_values=False)
        if k != "aksi"
    ]
    if params:
        return f"{fallback}?{urlencode(params)}"
    return fallback


def _parse_float_wajib(form, key: str, label: str, *, min_val: float, strict_gt: bool) -> float:
    raw = (form.get(key) or "").strip()
    if not raw:
        raise ValueError(f"{label} wajib diisi.")
    try:
        val = float(raw)
    except ValueError as exc:
        raise ValueError(f"{label} harus berupa angka yang valid.") from exc
    if not math.isfinite(val):
        raise ValueError(f"{label} harus berupa angka yang valid.")
    if strict_gt and val <= min_val:
        raise ValueError(f"{label} harus lebih besar dari {min_val:g}.")
    if not strict_gt and val < min_val:
        raise ValueError(f"{label} minimal {min_val:g}.")
    return val


def _parse_int_wajib(form, key: str, label: str, *, min_val: int = 0) -> int:
    raw = (form.get(key) or "").strip()
    if not raw:
        raise ValueError(f"{label} wajib diisi.")
    try:
        val = int(raw)
    except ValueError as exc:
        raise ValueError(f"{label} harus berupa bilangan bulat.") from exc
    if val < min_val:
        raise ValueError(f"{label} minimal {min_val}.")
    if val > _SQLITE_INT_MAX:
        raise ValueError(f"{label} melebihi batas bilangan yang didukung.")
    return val


def _validasi_input_properti(form, validasi_latih=None) -> dict:
    """Validasi ketat seluruh input form Tambah/Ubah properti; raise ValueError bila salah."""
    lokasi = (form.get("lokasi") or "").strip()
    if not lokasi:
        raise ValueError("Lokasi kabupaten/kota wajib dipilih.")

    luas_m2 = _parse_float_wajib(form, "luas_m2", "Luas tanah", min_val=0.0, strict_gt=True)

    lb_raw = (form.get("luas_bangunan") or "").strip()
    if lb_raw == "":
        luas_bangunan = None
    else:
        luas_bangunan = _parse_float_wajib(
            form, "luas_bangunan", "Luas bangunan", min_val=0.0, strict_gt=False
        )

    jumlah_kamar = _parse_int_wajib(form, "jumlah_kamar", "Jumlah kamar tidur", min_val=0)
    jumlah_kamar_mandi = _parse_int_wajib(
        form, "jumlah_kamar_mandi", "Jumlah kamar mandi", min_val=0
    )
    usia_bangunan = _parse_int_wajib(form, "usia_bangunan", "Usia bangunan", min_val=0)
    harga = _parse_float_wajib(form, "harga", "Harga properti", min_val=0.0, strict_gt=True)

    if validasi_latih is not None:
        nilai_latih, galat = validasi_latih({
            "luas_m2": luas_m2,
            "luas_bangunan": luas_bangunan,
            "jumlah_kamar": jumlah_kamar,
            "jumlah_kamar_mandi": jumlah_kamar_mandi,
            "usia_bangunan": usia_bangunan,
            "harga": harga,
        })
        if galat:
            raise ValueError(galat)
        luas_m2 = nilai_latih["luas_m2"]
        luas_bangunan = nilai_latih["luas_bangunan"]
        jumlah_kamar = nilai_latih["jumlah_kamar"]
        jumlah_kamar_mandi = nilai_latih["jumlah_kamar_mandi"]
        usia_bangunan = nilai_latih["usia_bangunan"]
        harga = nilai_latih["harga"]

    kategori_override = (form.get("kategori_harga") or "").strip()
    if kategori_override not in ("", "Murah", "Mahal"):
        raise ValueError("Kategori harga harus otomatis, Murah, atau Mahal.")

    return {
        "lokasi": lokasi,
        "luas_m2": luas_m2,
        "luas_bangunan": luas_bangunan,
        "jumlah_kamar": jumlah_kamar,
        "jumlah_kamar_mandi": jumlah_kamar_mandi,
        "usia_bangunan": usia_bangunan,
        "harga": harga,
        "kategori_override": kategori_override,
    }


def _bangun_query_riwayat(args):
    """Parse dan sanitasi parameter filter untuk `/admin/riwayat`."""
    q = (args.get("q") or "").strip()
    kota = (args.get("kota") or "").strip()
    kategori = (args.get("kategori") or "").strip()
    if kategori not in ("Murah", "Mahal"):
        kategori = ""
    jenis = (args.get("jenis") or "").strip().lower()
    if jenis not in ("prediksi", "budget"):
        jenis = ""

    dari, dari_warn = _parse_iso_date(args.get("dari"), "Dari")
    sampai, sampai_warn = _parse_iso_date(args.get("sampai"), "Sampai")
    warnings = [w for w in (dari_warn, sampai_warn) if w]
    if dari and sampai and dari > sampai:
        warnings.append(
            "Tanggal 'Dari' lebih besar daripada tanggal 'Sampai'; sesuaikan rentang tanggal."
        )

    page, per_page = _parse_page_per_page(args)
    return {
        "q": q,
        "kota": kota,
        "kategori": kategori,
        "jenis": jenis,
        "dari": dari or "",
        "sampai": sampai or "",
        "warnings": warnings,
        "page": page,
        "per_page": per_page,
    }


def _kumpulkan_data_riwayat(deps: dict, args):
    """Jalankan query filter lintas pengguna, agregat KPI, dan paginasi `history`."""
    f = _bangun_query_riwayat(args)
    where = []
    params = []

    if f["q"]:
        like_pat = _escape_like(f["q"])
        qid = _parse_query_id(f["q"])
        if qid is not None:
            where.append(
                "(h.id = ? OR LOWER(COALESCE(u.username, '')) LIKE ? ESCAPE '\\'"
                " OR LOWER(COALESCE(u.email, '')) LIKE ? ESCAPE '\\'"
                " OR LOWER(h.lokasi) LIKE ? ESCAPE '\\')"
            )
            params.extend([qid, like_pat, like_pat, like_pat])
        else:
            where.append(
                "(LOWER(COALESCE(u.username, '')) LIKE ? ESCAPE '\\'"
                " OR LOWER(COALESCE(u.email, '')) LIKE ? ESCAPE '\\'"
                " OR LOWER(h.lokasi) LIKE ? ESCAPE '\\')"
            )
            params.extend([like_pat, like_pat, like_pat])

    if f["kota"]:
        where.append("h.lokasi = ?")
        params.append(f["kota"])

    if f["kategori"]:
        where.append("h.kategori_harga = ?")
        params.append(f["kategori"])

    if f["jenis"]:
        where.append("h.sumber = ?")
        params.append(f["jenis"])

    if f["dari"]:
        where.append("date(h.created_at) >= ?")
        params.append(f["dari"])

    if f["sampai"]:
        where.append("date(h.created_at) <= ?")
        params.append(f["sampai"])

    where_sql = (" WHERE " + " AND ".join(where)) if where else ""
    base_from = (
        "FROM history h"
        " LEFT JOIN users u ON u.id = h.user_id"
        " LEFT JOIN cities c ON c.id = h.city_id"
    )

    con = deps["db"]()
    try:
        kota_riwayat = {
            r["lokasi"]
            for r in con.execute(
                "SELECT DISTINCT lokasi FROM history"
                " WHERE lokasi IS NOT NULL AND TRIM(lokasi) <> ''"
            ).fetchall()
        }
        cities = sorted(set(deps["city_options"](con)) | kota_riwayat)

        history_total = int(
            con.execute("SELECT COUNT(*) AS total FROM history").fetchone()["total"] or 0
        )

        agg_row = con.execute(
            f"SELECT COUNT(*) AS total_cocok,"
            f" COUNT(DISTINCT h.user_id) AS pengguna_unik,"
            f" AVG(h.estimasi_harga) AS rata_estimasi,"
            f" COALESCE(SUM(CASE WHEN h.kategori_harga='Murah' THEN 1 ELSE 0 END), 0) AS jumlah_murah,"
            f" COALESCE(SUM(CASE WHEN h.kategori_harga='Mahal' THEN 1 ELSE 0 END), 0) AS jumlah_mahal"
            f" {base_from}{where_sql}",
            params,
        ).fetchone()
        summary = dict(agg_row)
        total_filtered = int(summary["total_cocok"] or 0)

        total_pages = total_halaman(total_filtered, f["per_page"])
        page = min(max(f["page"], 1), total_pages)
        offset = (page - 1) * f["per_page"]

        rows = [
            dict(r)
            for r in con.execute(
                f"SELECT h.id, h.user_id, h.city_id, h.lokasi, h.luas_m2, h.luas_bangunan,"
                f" h.jumlah_kamar, h.jumlah_kamar_mandi, h.usia_bangunan,"
                f" h.estimasi_harga, h.rentang_bawah, h.rentang_atas,"
                f" h.kategori_harga, h.confidence, h.sumber, h.budget, h.created_at,"
                f" u.username, u.email, c.nama AS kota_kanonik, c.provinsi"
                f" {base_from}{where_sql}"
                f" ORDER BY h.id DESC LIMIT ? OFFSET ?",
                [*params, f["per_page"], offset],
            ).fetchall()
        ]
    finally:
        con.close()

    start_idx = (offset + 1) if total_filtered > 0 else 0
    end_idx = min(offset + len(rows), total_filtered) if total_filtered > 0 else 0
    has_active_filter = any([
        f["q"], f["kota"], f["kategori"], f["jenis"], f["dari"], f["sampai"],
    ])

    def page_url(target_page: int) -> str:
        query_params = {}
        if f["q"]:
            query_params["q"] = f["q"]
        if f["kota"]:
            query_params["kota"] = f["kota"]
        if f["kategori"]:
            query_params["kategori"] = f["kategori"]
        if f["jenis"]:
            query_params["jenis"] = f["jenis"]
        if f["dari"]:
            query_params["dari"] = f["dari"]
        if f["sampai"]:
            query_params["sampai"] = f["sampai"]
        if f["per_page"] != 25:
            query_params["per_page"] = f["per_page"]
        if target_page > 1:
            query_params["page"] = target_page
        return url_for("admin_panel.riwayat_list", **query_params)

    return {
        "rows": rows,
        "cities": cities,
        "filters": f,
        "summary": summary,
        "proporsi": _distribusi_kategori(summary["jumlah_murah"], summary["jumlah_mahal"]),
        "history_total": history_total,
        "total_filtered": total_filtered,
        "has_active_filter": has_active_filter,
        "page": page,
        "per_page": f["per_page"],
        "total_pages": total_pages,
        "start_idx": start_idx,
        "end_idx": end_idx,
        "page_numbers": _daftar_halaman_ringkas(page, total_pages),
        "page_url": page_url,
    }


def _bangun_query_pengguna(args):
    """Parse dan sanitasi parameter filter untuk `/admin/pengguna`."""
    q = (args.get("q") or "").strip()
    role = (args.get("role") or "").strip().lower()
    if role not in ("user", "admin"):
        role = ""
    status = (args.get("status") or "").strip().lower()
    if status not in ("aktif", "nonaktif"):
        status = ""
    page, per_page = _parse_page_per_page(args)
    return {
        "q": q,
        "role": role,
        "status": status,
        "page": page,
        "per_page": per_page,
    }


def _kumpulkan_data_pengguna(deps: dict, args):
    """Jalankan query filter pengguna, ringkasan akun, sesi aktif, dan paginasi."""
    f = _bangun_query_pengguna(args)
    where = []
    params = []

    if f["q"]:
        like_pat = _escape_like(f["q"])
        qid = _parse_query_id(f["q"])
        if qid is not None:
            where.append(
                "(u.id = ? OR LOWER(u.username) LIKE ? ESCAPE '\\'"
                " OR LOWER(u.email) LIKE ? ESCAPE '\\')"
            )
            params.extend([qid, like_pat, like_pat])
        else:
            where.append(
                "(LOWER(u.username) LIKE ? ESCAPE '\\'"
                " OR LOWER(u.email) LIKE ? ESCAPE '\\')"
            )
            params.extend([like_pat, like_pat])

    if f["role"]:
        where.append("u.role = ?")
        params.append(f["role"])

    if f["status"] == "aktif":
        where.append("u.is_active = 1")
    elif f["status"] == "nonaktif":
        where.append("u.is_active = 0")

    where_sql = (" WHERE " + " AND ".join(where)) if where else ""

    con = deps["db"]()
    try:
        summary_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COALESCE(SUM(CASE WHEN is_active=1 THEN 1 ELSE 0 END), 0) AS aktif,"
            " COALESCE(SUM(CASE WHEN is_active=0 THEN 1 ELSE 0 END), 0) AS nonaktif,"
            " COALESCE(SUM(CASE WHEN role='admin' THEN 1 ELSE 0 END), 0) AS admin"
            " FROM users"
        ).fetchone()
        total_sesi_aktif = int(
            con.execute(
                "SELECT COUNT(*) AS c FROM refresh_tokens"
                " WHERE revoked_at IS NULL AND expires_at > datetime('now')"
            ).fetchone()["c"] or 0
        )
        summary = {
            **dict(summary_row),
            "total_sesi_aktif": total_sesi_aktif,
        }

        total_filtered = int(
            con.execute(
                f"SELECT COUNT(*) AS total FROM users u{where_sql}", params
            ).fetchone()["total"] or 0
        )

        total_pages = total_halaman(total_filtered, f["per_page"])
        page = min(max(f["page"], 1), total_pages)
        offset = (page - 1) * f["per_page"]

        rows = [
            dict(r)
            for r in con.execute(
                "SELECT u.id, u.username, u.email, u.role, u.is_active,"
                " u.created_at, u.last_login_at,"
                " (SELECT COUNT(*) FROM refresh_tokens r"
                "  WHERE r.user_id = u.id AND r.revoked_at IS NULL"
                "    AND r.expires_at > datetime('now')) AS sesi_aktif,"
                " (SELECT COUNT(*) FROM history h WHERE h.user_id = u.id) AS jumlah_riwayat"
                f" FROM users u{where_sql}"
                " ORDER BY CASE WHEN u.role='admin' THEN 0 ELSE 1 END, u.id DESC"
                " LIMIT ? OFFSET ?",
                [*params, f["per_page"], offset],
            ).fetchall()
        ]
    finally:
        con.close()

    start_idx = (offset + 1) if total_filtered > 0 else 0
    end_idx = min(offset + len(rows), total_filtered) if total_filtered > 0 else 0
    has_active_filter = any([f["q"], f["role"], f["status"]])

    def page_url(target_page: int) -> str:
        query_params = {}
        if f["q"]:
            query_params["q"] = f["q"]
        if f["role"]:
            query_params["role"] = f["role"]
        if f["status"]:
            query_params["status"] = f["status"]
        if f["per_page"] != 25:
            query_params["per_page"] = f["per_page"]
        if target_page > 1:
            query_params["page"] = target_page
        return url_for("admin_panel.pengguna_list", **query_params)

    return {
        "rows": rows,
        "filters": f,
        "summary": summary,
        "current_admin_id": deps["id_admin"](),
        "total_filtered": total_filtered,
        "has_active_filter": has_active_filter,
        "page": page,
        "per_page": f["per_page"],
        "total_pages": total_pages,
        "start_idx": start_idx,
        "end_idx": end_idx,
        "page_numbers": _daftar_halaman_ringkas(page, total_pages),
        "page_url": page_url,
    }


def _bangun_query_model(args):
    """Parse dan sanitasi parameter filter & pengurutan untuk `/admin/model`."""
    q = (args.get("q") or "").strip()
    flt = (args.get("filter") or "").strip()
    if flt not in ("r2_negatif", "aman"):
        flt = ""
    urut = (args.get("urut") or "").strip()
    if urut not in ("n_desc", "r2_desc", "r2_asc", "mae_asc", "nama_asc"):
        urut = "n_desc"
    page, per_page = _parse_page_per_page(args)
    return {
        "q": q,
        "filter": flt,
        "urut": urut,
        "page": page,
        "per_page": per_page,
    }


def _kumpulkan_data_model(deps: dict, args):
    """Kumpulkan metrik model, provenance, kesegaran DB, dan evaluasi kota."""
    f = _bangun_query_model(args)
    root_dir = deps.get("ROOT") or os.path.dirname(
        os.path.dirname(os.path.abspath(__file__))
    )
    metrics_raw = muat_metrics_json(root_dir)
    metrics = ringkasan_metrics(metrics_raw)
    metrics_tersedia = bool(
        metrics
        and (
            metrics["random_forest"]
            or metrics["baseline_linreg"]
            or metrics["klasifikasi"]
            or metrics["per_kota"]
        )
    )

    dok_loader = deps.get("load_dokumentasi")
    dok_raw = dok_loader() if dok_loader else None
    dok = dok_raw if isinstance(dok_raw, dict) else None

    con = deps["db"]()
    try:
        ds_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COALESCE(SUM(CASE WHEN sumber='manual-web' THEN 1 ELSE 0 END), 0) AS manual_web"
            " FROM properti"
        ).fetchone()
        total_db = int(ds_row["total"] or 0)
        manual_web = int(ds_row["manual_web"] or 0)
    finally:
        con.close()

    kesegaran = _ringkasan_kesegaran(dok, total_db)
    if kesegaran["tersedia"]:
        status_kesegaran = "sinkron" if kesegaran["sinkron"] else "perlu_retrain"
    else:
        status_kesegaran = "belum_ada"

    rf = (metrics["random_forest"] if metrics else None) or {}
    lin = (metrics["baseline_linreg"] if metrics else None) or {}
    cls = (metrics["klasifikasi"] if metrics else None) or {}

    cm_raw = cls.get("confusion_matrix")
    labels_raw = cls.get("labels")
    confusion = None
    if (
        isinstance(cm_raw, list)
        and len(cm_raw) == 2
        and all(isinstance(r, list) and len(r) == 2 for r in cm_raw)
        and isinstance(labels_raw, list)
        and len(labels_raw) == 2
    ):
        matrix = []
        total_cm = 0
        for row in cm_raw:
            baris_angka = []
            for val in row:
                try:
                    num_val = int(val)
                except (TypeError, ValueError):
                    num_val = 0
                baris_angka.append(num_val)
                total_cm += num_val
            matrix.append(baris_angka)
        confusion = {
            "labels": [str(labels_raw[0]), str(labels_raw[1])],
            "matrix": matrix,
            "total": total_cm,
        }

    all_cities = []
    for item in (metrics["per_kota"] if metrics else []):
        try:
            n_val = int(item.get("n") or 0)
        except (TypeError, ValueError):
            n_val = 0
        r2_val = item.get("r2")
        mae_val = item.get("mae_rupiah")
        if r2_val is not None and r2_val < 0:
            status_kode = "r2_negatif"
            status_label = "R² Negatif"
        elif n_val >= 100 and r2_val is not None and r2_val >= 0:
            status_kode = "aman"
            status_label = "Aman (n≥100)"
        else:
            status_kode = "tipis"
            status_label = "Sampel Tipis"
        all_cities.append({
            "kota": item["kota"],
            "n": n_val,
            "mae_rupiah": mae_val,
            "r2": r2_val,
            "status_kode": status_kode,
            "status_label": status_label,
        })

    city_summary = {
        "total_kota": len(all_cities),
        "kota_r2_negatif": sum(
            1 for c in all_cities if c["r2"] is not None and c["r2"] < 0
        ),
        "kota_aman": sum(
            1 for c in all_cities
            if c["n"] >= 100 and c["r2"] is not None and c["r2"] >= 0
        ),
    }

    filtered = list(all_cities)
    if f["q"]:
        q_low = f["q"].lower()
        filtered = [c for c in filtered if q_low in c["kota"].lower()]
    if f["filter"] == "r2_negatif":
        filtered = [c for c in filtered if c["r2"] is not None and c["r2"] < 0]
    elif f["filter"] == "aman":
        filtered = [
            c for c in filtered
            if c["n"] >= 100 and c["r2"] is not None and c["r2"] >= 0
        ]

    if f["urut"] == "r2_desc":
        filtered.sort(
            key=lambda c: (
                c["r2"] is None,
                -(c["r2"] if c["r2"] is not None else 0.0),
                -c["n"],
                c["kota"].lower(),
            )
        )
    elif f["urut"] == "r2_asc":
        filtered.sort(
            key=lambda c: (
                c["r2"] is None,
                c["r2"] if c["r2"] is not None else 0.0,
                -c["n"],
                c["kota"].lower(),
            )
        )
    elif f["urut"] == "mae_asc":
        filtered.sort(
            key=lambda c: (
                c["mae_rupiah"] is None,
                c["mae_rupiah"] if c["mae_rupiah"] is not None else 0.0,
                -c["n"],
                c["kota"].lower(),
            )
        )
    elif f["urut"] == "nama_asc":
        filtered.sort(key=lambda c: c["kota"].lower())
    else:
        filtered.sort(key=lambda c: (-c["n"], c["kota"].lower()))

    total_filtered = len(filtered)
    total_pages = total_halaman(total_filtered, f["per_page"])
    page = min(max(f["page"], 1), total_pages)
    offset = (page - 1) * f["per_page"]
    rows = filtered[offset : offset + f["per_page"]]
    start_idx = (offset + 1) if total_filtered > 0 else 0
    end_idx = min(offset + len(rows), total_filtered) if total_filtered > 0 else 0
    has_active_filter = any([f["q"], f["filter"], f["urut"] != "n_desc"])

    def page_url(target_page: int) -> str:
        query_params = {}
        if f["q"]:
            query_params["q"] = f["q"]
        if f["filter"]:
            query_params["filter"] = f["filter"]
        if f["urut"] != "n_desc":
            query_params["urut"] = f["urut"]
        if f["per_page"] != 25:
            query_params["per_page"] = f["per_page"]
        if target_page > 1:
            query_params["page"] = target_page
        return url_for("admin_panel.model_metrik", **query_params)

    provenance = (dok.get("provenance") or {}) if dok else {}
    ringkasan_dok = (dok.get("ringkasan") or {}) if dok else {}
    evaluasi_jujur = (dok.get("evaluasi_jujur") or {}) if dok else {}

    return {
        "metrics_tersedia": metrics_tersedia,
        "rf": rf,
        "lin": lin,
        "cls": cls,
        "confusion": confusion,
        "dok": dok,
        "provenance": provenance,
        "ringkasan_dok": ringkasan_dok,
        "evaluasi_jujur": evaluasi_jujur,
        "total_db": total_db,
        "manual_web": manual_web,
        "kesegaran": kesegaran,
        "status_kesegaran": status_kesegaran,
        "city_summary": city_summary,
        "rows": rows,
        "filters": f,
        "total_filtered": total_filtered,
        "has_active_filter": has_active_filter,
        "page": page,
        "per_page": f["per_page"],
        "total_pages": total_pages,
        "start_idx": start_idx,
        "end_idx": end_idx,
        "page_numbers": _daftar_halaman_ringkas(page, total_pages),
        "page_url": page_url,
    }


def _kumpulkan_data_kualitas(deps: dict, args) -> dict:
    """Ringkas kesiapan dataset per wilayah terhadap ambang 100 baris dan kelengkapan kolom."""
    con = deps["db"]()
    try:
        total_row = con.execute(
            "SELECT COUNT(*) AS total,"
            " COALESCE(SUM(CASE WHEN luas_bangunan IS NULL THEN 1 ELSE 0 END), 0) AS tanpa_lb,"
            " COALESCE(SUM(CASE WHEN usia_bangunan IS NULL THEN 1 ELSE 0 END), 0) AS tanpa_usia,"
            " COALESCE(SUM(CASE WHEN COALESCE(TRIM(kategori_harga), '') = '' THEN 1 ELSE 0 END), 0) AS tanpa_kategori,"
            " COALESCE(SUM(CASE WHEN sumber='manual-web' THEN 1 ELSE 0 END), 0) AS manual_web"
            " FROM properti"
        ).fetchone()
        total = int(total_row["total"] or 0)

        kota_rows = [
            dict(r)
            for r in con.execute(
                "SELECT COALESCE(c.nama, p.lokasi) AS kota, COUNT(*) AS jumlah"
                " FROM properti p"
                " LEFT JOIN cities c ON c.id = p.city_id"
                " GROUP BY COALESCE(c.nama, p.lokasi)"
                " ORDER BY jumlah DESC, kota ASC"
            ).fetchall()
        ]

        sumber_rows = [
            dict(r)
            for r in con.execute(
                "SELECT COALESCE(NULLIF(TRIM(sumber), ''), 'tanpa sumber') AS sumber,"
                " COUNT(*) AS jumlah"
                " FROM properti GROUP BY 1 ORDER BY jumlah DESC, sumber ASC"
            ).fetchall()
        ]
    finally:
        con.close()

    kota_terisi = len(kota_rows)
    kota_aman = sum(1 for r in kota_rows if r["jumlah"] >= AMBANG_AMAN)
    tipis_rows = [r for r in kota_rows if r["jumlah"] < AMBANG_AMAN]

    buckets_def = (
        ("1-9 baris", 1, 9),
        ("10-49 baris", 10, 49),
        ("50-99 baris", 50, 99),
        ("100-499 baris", 100, 499),
        ("500-999 baris", 500, 999),
        ("1.000+ baris", 1000, None),
    )
    buckets = []
    for label, bawah, atas in buckets_def:
        jumlah_kota = sum(
            1 for r in kota_rows
            if r["jumlah"] >= bawah and (atas is None or r["jumlah"] <= atas)
        )
        buckets.append({
            "label": label,
            "jumlah_kota": jumlah_kota,
            "aman": bawah >= AMBANG_AMAN,
        })
    max_bucket = max((b["jumlah_kota"] for b in buckets), default=0) or 1
    for b in buckets:
        b["tinggi_px"] = max(4, round((b["jumlah_kota"] / max_bucket) * 130))

    tipis = [
        {**r, "kurang": AMBANG_AMAN - r["jumlah"]}
        for r in tipis_rows[:20]
    ]

    max_sumber = max((r["jumlah"] for r in sumber_rows), default=0) or 1
    for r in sumber_rows:
        r["persen_lebar"] = round((r["jumlah"] / max_sumber) * 100, 1)

    return {
        "ringkasan": {
            "total": total,
            "kota_terisi": kota_terisi,
            "kota_aman": kota_aman,
            "kota_tipis": len(tipis_rows),
            "tanpa_lb": int(total_row["tanpa_lb"] or 0),
            "tanpa_usia": int(total_row["tanpa_usia"] or 0),
            "tanpa_kategori": int(total_row["tanpa_kategori"] or 0),
            "manual_web": int(total_row["manual_web"] or 0),
            "persen_tanpa_lb": round((int(total_row["tanpa_lb"] or 0) / total) * 100, 1) if total else 0.0,
            "persen_aman": round((kota_aman / kota_terisi) * 100, 1) if kota_terisi else 0.0,
        },
        "buckets": buckets,
        "sumber": sumber_rows,
        "tipis": tipis,
        "tipis_total": len(tipis_rows),
        "ambang": AMBANG_AMAN,
    }


def _kumpulkan_data_pengaturan(deps: dict) -> dict:
    """Ambil profil admin aktif (non-secret) dan indikator keamanan runtime."""
    uid = deps["id_admin"]()
    con = deps["db"]()
    try:
        admin_row = (
            con.execute(
                "SELECT id, username, email, role, is_active, created_at, last_login_at"
                " FROM users WHERE id = ?",
                (uid,),
            ).fetchone()
            if uid is not None
            else None
        )
        sesi_akun_aktif = (
            int(
                con.execute(
                    "SELECT COUNT(*) AS c FROM refresh_tokens"
                    " WHERE user_id = ? AND revoked_at IS NULL"
                    " AND expires_at > datetime('now')",
                    (uid,),
                ).fetchone()["c"]
                or 0
            )
            if uid is not None
            else 0
        )
        total_admin_aktif = int(
            con.execute(
                "SELECT COUNT(*) AS c FROM users WHERE role='admin' AND is_active=1"
            ).fetchone()["c"]
            or 0
        )
        total_sesi_aktif = int(
            con.execute(
                "SELECT COUNT(*) AS c FROM refresh_tokens"
                " WHERE revoked_at IS NULL AND expires_at > datetime('now')"
            ).fetchone()["c"]
            or 0
        )
    finally:
        con.close()

    admin_user = dict(admin_row) if admin_row is not None else None
    maks_email, jendela_email = auth_mod.BATAS_LOGIN_EMAIL
    maks_ip, jendela_ip = auth_mod.BATAS_LOGIN_IP
    batas_rate_limit = (
        f"{maks_email} percobaan / {max(1, jendela_email // 60)} menit per email, "
        f"{maks_ip} / {max(1, jendela_ip // 60)} menit per IP"
    )

    keamanan = {
        "cookie_secure": bool(current_app.config.get("SESSION_COOKIE_SECURE")),
        "cookie_httponly": bool(current_app.config.get("SESSION_COOKIE_HTTPONLY")),
        "cookie_samesite": current_app.config.get("SESSION_COOKIE_SAMESITE") or "Tidak disetel",
        "total_admin_aktif": total_admin_aktif,
        "total_sesi_aktif": total_sesi_aktif,
        "batas_rate_limit": batas_rate_limit,
    }

    return {
        "admin_user": admin_user,
        "sesi_akun_aktif": sesi_akun_aktif,
        "keamanan": keamanan,
        "min_panjang_sandi": auth_mod.PANJANG_MIN_SANDI,
    }


def create_admin_blueprint(deps: dict) -> Blueprint:
    """Bangun Blueprint `admin_panel` dengan dependensi terinjeksi."""
    bp = Blueprint("admin_panel", __name__)
    bp.deps = deps
    login_required = deps["login_required"]

    @bp.get("/admin/pengaturan")
    @login_required
    def pengaturan_view():
        data = _kumpulkan_data_pengaturan(deps)
        if data["admin_user"] is None:
            session.clear()
            return redirect(url_for("login"))
        return render_template(
            "admin/pengaturan.html",
            active_menu="pengaturan",
            **data,
        )

    @bp.post("/admin/pengaturan/sandi")
    @login_required
    def pengaturan_ganti_sandi():
        target_url = url_for("admin_panel.pengaturan_view")
        sandi_lama = request.form.get("sandi_lama") or ""
        sandi_baru = request.form.get("sandi_baru") or ""
        konfirmasi_sandi = request.form.get("konfirmasi_sandi") or ""

        if not sandi_lama or not sandi_baru or not konfirmasi_sandi:
            flash("Semua kolom kata sandi wajib diisi.", "danger")
            return redirect(target_url)

        if sandi_baru != konfirmasi_sandi:
            flash("Konfirmasi kata sandi baru tidak cocok.", "danger")
            return redirect(target_url)

        if sandi_baru == sandi_lama:
            flash("Kata sandi baru tidak boleh sama dengan kata sandi lama.", "danger")
            return redirect(target_url)

        uid = deps["id_admin"]()
        if uid is None:
            session.clear()
            return redirect(url_for("login"))

        con = deps["db"]()
        try:
            user = auth_mod.ambil_user(con, user_id=uid)
            if user is None:
                flash("Akun admin aktif tidak ditemukan.", "danger")
                return redirect(target_url)

            if not auth_mod.sandi_benar(con, uid, sandi_lama):
                flash("Kata sandi lama tidak sesuai.", "danger")
                return redirect(target_url)

            try:
                auth_mod.ganti_sandi(con, user["email"], sandi_baru)
            except ValueError as err:
                flash(str(err).capitalize() + ".", "danger")
                return redirect(target_url)
        finally:
            con.close()

        flash(
            "Kata sandi berhasil diperbarui. Seluruh sesi API/perangkat aktif akun ini telah dicabut.",
            "success",
        )
        return redirect(target_url)

    @bp.get("/admin/model")
    @login_required
    def model_metrik():
        data = _kumpulkan_data_model(deps, request.args)
        return render_template(
            "admin/model.html",
            active_menu="model",
            **data,
        )

    @bp.get("/admin/kualitas")
    @login_required
    def kualitas_data():
        data = _kumpulkan_data_kualitas(deps, request.args)
        return render_template(
            "admin/kualitas.html",
            active_menu="kualitas",
            **data,
        )

    @bp.get("/admin/pengguna")
    @login_required
    def pengguna_list():
        data = _kumpulkan_data_pengguna(deps, request.args)
        return render_template(
            "admin/pengguna.html",
            active_menu="pengguna",
            **data,
        )

    @bp.get("/admin/riwayat")
    @login_required
    def riwayat_list():
        data = _kumpulkan_data_riwayat(deps, request.args)
        return render_template(
            "admin/riwayat.html",
            active_menu="riwayat",
            **data,
        )

    @bp.get("/admin/properti")
    @login_required
    def properti_list():
        data = _kumpulkan_data_properti(deps, request.args)
        return render_template(
            "admin/properti.html",
            active_menu="properti",
            **data,
        )

    @bp.post("/admin/properti/tambah")
    @login_required
    def properti_tambah():
        next_url = _safe_properti_next(request.form.get("next"))
        try:
            data = _validasi_input_properti(request.form, deps.get("validasi_latih"))
        except ValueError as err:
            flash(str(err), "danger")
            return redirect(next_url)

        con = deps["db"]()
        try:
            cid = deps["city_id_for"](con, data["lokasi"])
            kota_row = (
                con.execute("SELECT nama FROM cities WHERE id = ?", (cid,)).fetchone()
                if cid is not None
                else None
            )
            if cid is None or kota_row is None:
                flash("Lokasi kota tidak terdaftar atau tidak aktif.", "danger")
                return redirect(next_url)

            nama_kota = kota_row["nama"]
            kategori = data["kategori_override"] or deps["kategori_dari_median"](
                con, cid, data["harga"]
            )
            con.execute(
                "INSERT INTO properti (sumber, lokasi, city_id, luas_m2, luas_bangunan,"
                " jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, harga, kategori_harga)"
                " VALUES (?,?,?,?,?,?,?,?,?,?)",
                (
                    "manual-web",
                    nama_kota,
                    cid,
                    data["luas_m2"],
                    data["luas_bangunan"],
                    data["jumlah_kamar"],
                    data["jumlah_kamar_mandi"],
                    data["usia_bangunan"],
                    data["harga"],
                    kategori,
                ),
            )
            con.commit()
        finally:
            con.close()

        flash("Data properti berhasil ditambahkan.", "success")
        return redirect(next_url)

    @bp.post("/admin/properti/<int:pid>/ubah")
    @login_required
    def properti_ubah(pid):
        next_url = _safe_properti_next(request.form.get("next"))
        try:
            data = _validasi_input_properti(request.form, deps.get("validasi_latih"))
        except ValueError as err:
            flash(str(err), "danger")
            return redirect(next_url)

        con = deps["db"]()
        try:
            ada = con.execute("SELECT id FROM properti WHERE id = ?", (pid,)).fetchone()
            if ada is None:
                flash("Data properti tidak ditemukan.", "danger")
                return redirect(next_url)

            cid = deps["city_id_for"](con, data["lokasi"])
            kota_row = (
                con.execute("SELECT nama FROM cities WHERE id = ?", (cid,)).fetchone()
                if cid is not None
                else None
            )
            if cid is None or kota_row is None:
                flash("Lokasi kota tidak terdaftar atau tidak aktif.", "danger")
                return redirect(next_url)

            nama_kota = kota_row["nama"]
            kategori = data["kategori_override"] or deps["kategori_dari_median"](
                con, cid, data["harga"]
            )
            con.execute(
                "UPDATE properti SET lokasi = ?, city_id = ?, luas_m2 = ?, luas_bangunan = ?,"
                " jumlah_kamar = ?, jumlah_kamar_mandi = ?, usia_bangunan = ?, harga = ?,"
                " kategori_harga = ? WHERE id = ?",
                (
                    nama_kota,
                    cid,
                    data["luas_m2"],
                    data["luas_bangunan"],
                    data["jumlah_kamar"],
                    data["jumlah_kamar_mandi"],
                    data["usia_bangunan"],
                    data["harga"],
                    kategori,
                    pid,
                ),
            )
            con.commit()
        finally:
            con.close()

        flash(f"Data properti #{pid} berhasil diperbarui.", "success")
        return redirect(next_url)

    @bp.post("/admin/properti/<int:pid>/hapus")
    @login_required
    def properti_hapus(pid):
        next_url = _safe_properti_next(request.form.get("next"))
        con = deps["db"]()
        try:
            cur = con.execute("DELETE FROM properti WHERE id = ?", (pid,))
            con.commit()
            terhapus = cur.rowcount
        finally:
            con.close()

        if terhapus > 0:
            flash(f"Data properti #{pid} berhasil dihapus.", "success")
        else:
            flash("Data properti tidak ditemukan.", "danger")
        return redirect(next_url)

    return bp

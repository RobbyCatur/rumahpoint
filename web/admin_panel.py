"""Kerangka Blueprint Panel Admin Rumah Point.

Seluruh akses database, decorator otorisasi, dan konfigurasi disuntikkan melalui
parameter `deps` agar test (`monkeypatch.setattr(webapp, "DB", ...)`) dan
mode WSGI tetap konsisten tanpa impor sirkular atau snapshot nilai lama.
"""
import json
import math
import os

from flask import Blueprint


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


def create_admin_blueprint(deps: dict) -> Blueprint:
    """Bangun Blueprint `admin_panel` dengan dependensi terinjeksi."""
    bp = Blueprint("admin_panel", __name__)
    bp.deps = deps  # Disimpan pada blueprint untuk rute Fase 2–4 tanpa state global.
    return bp

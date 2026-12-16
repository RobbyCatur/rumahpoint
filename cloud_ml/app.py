import json
import math
import os

import joblib
import numpy as np
import pandas as pd
from flask import Flask, jsonify, request
from flask_cors import CORS

MODEL_DIR = (os.getenv("RP_MODEL_DIR")
             or os.path.join(os.path.dirname(os.path.abspath(__file__)), "model"))
META = json.load(open(os.path.join(MODEL_DIR, "meta.json"), encoding="utf-8"))
NUM_FEATURES = META["num_features"]
CAT_FEATURES = META["cat_features"]
CITY_TIERS = META.get("city_tiers", {})
# Garis "cukup data" yang sama dengan ml/build_wilayah.py (bendera `didukung` di asset mobile).
AMAN_MIN = 100
PERINGATAN_KURANG_DATA = ("Model belum punya cukup data untuk wilayah ini "
                          "— estimasi bisa kurang akurat.")
# Batas input yang wajar, sinkron dengan form mobile (prediction & budget).
# Di luar batas ini model memberi angka tidak stabil (lihat dokumentasi.json
# §11.5: galat membengkak di spesifikasi yang tidak ada di data latih).
BATAS_INPUT = {
    "luas_m2": (10.0, 2000.0),
    "luas_bangunan": (10.0, 2000.0),
    "jumlah_kamar": (1, 8),
    "jumlah_kamar_mandi": (1, 6),
}
# ml/build_wilayah.py menulis jumlah baris per nama entitas wilayah (nama yang dikirim mobile).
# Kalau file itu belum ada (belum pernah training ulang sejak perubahan ini), pakai nama mentah
# dari meta.json.
CAKUPAN_PATH = os.path.join(MODEL_DIR, "cakupan_wilayah.json")
if os.path.exists(CAKUPAN_PATH):
    with open(CAKUPAN_PATH, encoding="utf-8") as f:
        CAKUPAN = json.load(f)
else:
    CAKUPAN = {c: int(v["n"]) for c, v in CITY_TIERS.items()}

# Profil tipikal per kab/kota, dihitung ml/build_profil_kota.py dari data latih.
# Dipakai rekomendasi budget untuk mengisi detail yang tidak diisi user.
PROFIL_PATH = os.path.join(MODEL_DIR, "profil_kota.json")
if os.path.exists(PROFIL_PATH):
    with open(PROFIL_PATH, encoding="utf-8") as f:
        PROFIL_KOTA = json.load(f)
else:
    PROFIL_KOTA = {}

reg_model = joblib.load(os.path.join(MODEL_DIR, "price_regression.joblib"))
clf_model = joblib.load(os.path.join(MODEL_DIR, "kategori_classifier.joblib"))
try:
    _MEDIAN_BANGUNAN = float(META["median_luas_bangunan"])
except KeyError:
    _MEDIAN_BANGUNAN = float("nan")

app = Flask(__name__)
CORS(app)  # izinkan request lintas-origin (uji via Chrome/desktop)


def _to_frame(payload: dict) -> pd.DataFrame:
    lb = payload.get("luas_bangunan", None)
    lb = float(lb) if lb not in (None, "", 0) else _MEDIAN_BANGUNAN
    row = {
        "luas_m2": float(payload.get("luas_m2", 0) or 0),
        "jumlah_kamar": float(payload.get("jumlah_kamar", 0) or 0),
        "jumlah_kamar_mandi": float(payload.get("jumlah_kamar_mandi", 0) or 0),
        "luas_bangunan": lb,
        "lokasi": str(payload.get("lokasi", "")).replace("Jak. Utara", "Jakarta Utara").strip(),
    }
    return pd.DataFrame([row])


@app.get("/health")
def health():
    return jsonify({"status": "ok", "model": "Rumah Point"})


@app.post("/predict")
def predict():
    payload = request.get_json(silent=True) or {}
    required = ["luas_m2", "jumlah_kamar", "jumlah_kamar_mandi", "lokasi"]
    missing = [k for k in required if payload.get(k) in (None, "")]
    if missing:
        return jsonify({"error": "field hilang", "missing": missing}), 400

    df = _to_frame(payload)
    log_price = reg_model.predict(df)[0]
    harga = float(10 ** log_price)
    kategori = str(clf_model.predict(df)[0])
    proba = clf_model.predict_proba(df)[0]
    conf = float(np.max(proba))
    # Rentang empiris: p25–p75 harga per kota bila ada, fallback ke median global.
    lokasi = df.iloc[0]["lokasi"]
    cukup_data = CAKUPAN.get(lokasi, 0) >= AMAN_MIN
    profil = PROFIL_KOTA.get(lokasi, {})
    p25 = profil.get("p25_harga") or META.get("p25_harga")
    p75 = profil.get("p75_harga") or META.get("p75_harga")
    return jsonify({
        "estimasi_harga_rupiah": int(round(harga, -5)),
        "estimasi_harga_string": _rupiah(harga),
        "kategori_harga": kategori,
        "confidence": round(conf, 3),
        "cukup_data": cukup_data,
        "peringatan": None if cukup_data else PERINGATAN_KURANG_DATA,
        "rentang_bawah": _rupiah(p25) if p25 else _rupiah(harga * 0.75),
        "rentang_atas": _rupiah(p75) if p75 else _rupiah(harga * 1.25),
        "input": df.iloc[0].to_dict(),
    })


def _profil_untuk(lokasi: str) -> dict:
    """Profil tipikal kota; jatuh ke median global bila kota belum terpetakan."""
    profil = PROFIL_KOTA.get(lokasi)
    if profil:
        hasil = dict(profil)
    else:
        hasil = {
            "provinsi": "",
            "model_lokasi": lokasi,
            "n": int(CAKUPAN.get(lokasi, 0)),
            "median_luas_m2": float(META.get("median_luas_m2", 98)),
            "p25_luas_m2": None,
            "p75_luas_m2": None,
            "median_luas_bangunan": float(META.get("median_luas_bangunan", 63)),
            "median_kamar": int(META.get("median_jumlah_kamar", 2)),
            "median_kamar_mandi": int(META.get("median_jumlah_kamar_mandi", 2)),
            "median_harga": None,
            "p25_harga": None,
            "p75_harga": None,
            "median_harga_per_m2": None,
        }
    hasil["cukup_data"] = int(CAKUPAN.get(lokasi, hasil.get("n", 0))) >= AMAN_MIN
    return hasil


def _prediksi_spesifikasi(spesifikasi: dict, model_lokasi: str) -> dict:
    df = _to_frame({
        "luas_m2": spesifikasi["luas_m2"],
        "luas_bangunan": spesifikasi["luas_bangunan"],
        "jumlah_kamar": spesifikasi["jumlah_kamar"],
        "jumlah_kamar_mandi": spesifikasi["jumlah_kamar_mandi"],
        "lokasi": model_lokasi,
    })
    harga = float(10 ** reg_model.predict(df)[0])
    kategori = str(clf_model.predict(df)[0])
    proba = clf_model.predict_proba(df)[0]
    return {
        "estimasi_harga_rupiah": int(round(harga, -5)),
        "estimasi_harga_string": _rupiah(harga),
        "kategori_harga": kategori,
        "confidence": round(float(np.max(proba)), 3),
        "_harga": harga,
    }


def _spek_tipikal(luas: float, profil: dict) -> dict:
    """Spesifikasi wajar untuk satu luas tanah, memakai rasio tipikal kota."""
    luas = min(max(float(luas), 20.0), 500.0)
    dasar_luas = float(profil.get("median_luas_m2") or luas)
    rasio = luas / dasar_luas if dasar_luas > 0 else 1.0
    lb_dasar = float(profil.get("median_luas_bangunan") or luas * 0.7)
    lb = lb_dasar * rasio
    kamar = max(1, round((profil.get("median_kamar") or 2) * rasio))
    km = max(1, round((profil.get("median_kamar_mandi") or 2) * rasio))
    return {
        "luas_m2": round(luas, 1),
        "luas_bangunan": round(min(max(lb, 20.0), 500.0), 1),
        "jumlah_kamar": min(kamar, BATAS_INPUT["jumlah_kamar"][1]),
        "jumlah_kamar_mandi": min(km, BATAS_INPUT["jumlah_kamar_mandi"][1]),
    }


def _spesifikasi_input(profil: dict, opsional: dict) -> dict:
    """Isi setiap detail yang kosong dari median kota, lalu pertahankan input."""
    spek = {
        "luas_m2": float(profil.get("median_luas_m2") or META.get("median_luas_m2", 98)),
        "luas_bangunan": float(profil.get("median_luas_bangunan")
                               or META.get("median_luas_bangunan", 63)),
        "jumlah_kamar": int(profil.get("median_kamar")
                            or META.get("median_jumlah_kamar", 2)),
        "jumlah_kamar_mandi": int(profil.get("median_kamar_mandi")
                                  or META.get("median_jumlah_kamar_mandi", 2)),
    }
    spek.update(opsional)
    return spek


def _kandidat_budget(profil: dict, model_lokasi: str) -> list:
    """Nilai seluruh kandidat sekaligus karena harga RF tidak selalu monoton."""
    luas_kandidat = set(np.linspace(20.0, 500.0, 97))
    luas_kandidat.add(min(max(float(profil.get("median_luas_m2") or 98), 20), 500))
    spesifikasi = [_spek_tipikal(luas, profil) for luas in sorted(luas_kandidat)]
    frame = pd.concat([
        _to_frame({**spek, "lokasi": model_lokasi}) for spek in spesifikasi
    ], ignore_index=True)
    harga = 10 ** reg_model.predict(frame)
    return list(zip(spesifikasi, harga))


def _lengkapi_hasil(prediksi: dict, budget: int) -> dict:
    selisih = prediksi["estimasi_harga_rupiah"] - budget
    nominal = f"Rp {abs(selisih):,}".replace(",", ".")
    if selisih == 0:
        posisi = "sesuai"
        selisih_string = "Sesuai budget"
    elif selisih > 0:
        posisi = "di_atas"
        selisih_string = f"Budget kurang {nominal}"
    else:
        posisi = "di_bawah"
        selisih_string = f"Sisa budget {nominal}"
    hasil = {k: v for k, v in prediksi.items() if not k.startswith("_")}
    hasil["selisih"] = selisih
    hasil["selisih_persen"] = round(selisih / budget * 100, 2)
    hasil["selisih_string"] = selisih_string
    hasil["posisi"] = posisi
    return hasil


@app.post("/recommend-budget")
def recommend_budget():
    """Rekomendasi properti dari budget.

    Tanpa detail opsional: hingga tiga kandidat dengan target 90%, 100%, 110%
    dari budget. Dengan detail opsional: estimasi spesifikasi yang diberikan,
    isian median kota untuk detail kosong, dan selisih terhadap budget.
    """
    payload = request.get_json(silent=True)
    if not isinstance(payload, dict):
        return jsonify({"error": "body harus berupa objek JSON"}), 400
    lokasi = payload.get("lokasi")
    if not isinstance(lokasi, str):
        return jsonify({"error": "lokasi harus berupa teks"}), 400
    lokasi = lokasi.strip()
    if not lokasi:
        return jsonify({"error": "field hilang", "missing": ["lokasi"]}), 400
    try:
        angka_budget = float(payload.get("budget", 0))
    except (TypeError, ValueError, OverflowError):
        return jsonify({"error": "budget harus berupa angka"}), 400
    if isinstance(payload.get("budget"), bool) or not math.isfinite(angka_budget):
        return jsonify({"error": "budget harus berupa angka yang valid"}), 400
    if angka_budget < 1:
        return jsonify({"error": "budget harus lebih dari nol"}), 400
    if angka_budget > 1_000_000_000_000_000:
        return jsonify({"error": "budget di luar jangkauan"}), 400
    budget = int(angka_budget)

    opsional = {}
    for kunci in ("luas_m2", "luas_bangunan", "jumlah_kamar",
                  "jumlah_kamar_mandi"):
        nilai = payload.get(kunci)
        if nilai in (None, ""):
            continue
        try:
            angka = float(nilai)
        except (TypeError, ValueError, OverflowError):
            return jsonify({"error": f"{kunci} harus berupa angka"}), 400
        if (isinstance(nilai, bool) or not math.isfinite(angka)
                or angka > np.finfo(np.float32).max):
            return jsonify({"error": f"{kunci} harus berupa angka yang valid"}), 400
        if angka <= 0:
            return jsonify({"error": f"{kunci} harus lebih dari nol"}), 400
        if kunci in ("jumlah_kamar", "jumlah_kamar_mandi"):
            if not angka.is_integer():
                return jsonify({"error": f"{kunci} harus berupa bilangan bulat"}), 400
            angka = int(angka)
        lo, hi = BATAS_INPUT[kunci]
        if not (lo <= angka <= hi):
            return jsonify({
                "error": (f"{kunci} di luar rentang wajar "
                          f"({lo:g}–{hi:g}) untuk estimasi yang stabil")
            }), 400
        opsional[kunci] = angka

    profil = _profil_untuk(lokasi)
    model_lokasi = profil.get("model_lokasi") or lokasi
    cukup = bool(profil["cukup_data"])
    peringatan = None if cukup else PERINGATAN_KURANG_DATA

    hasil = {
        "mode": "tepat" if opsional else "rekomendasi",
        "budget": budget,
        "budget_string": _rupiah(budget),
        "lokasi": lokasi,
        "provinsi": profil.get("provinsi", ""),
        "cukup_data": cukup,
        "peringatan": peringatan,
        "profil": {
            kunci: profil.get(kunci)
            for kunci in (
                "n", "median_luas_m2", "median_luas_bangunan",
                "median_kamar", "median_kamar_mandi",
                "median_harga", "median_harga_per_m2",
            )
        },
    }

    if opsional:
        spek = _spesifikasi_input(profil, opsional)
        prediksi = _prediksi_spesifikasi(spek, model_lokasi)
        hasil["prediksi"] = _lengkapi_hasil(prediksi, budget)
        hasil["prediksi"]["spesifikasi"] = spek
        return jsonify(hasil)

    kandidat = _kandidat_budget(profil, model_lokasi)
    opsi = []
    for faktor in (0.9, 1.0, 1.1):
        spek, _ = min(
            kandidat, key=lambda item: abs(item[1] - budget * faktor)
        )
        prediksi = _prediksi_spesifikasi(spek, model_lokasi)
        item = _lengkapi_hasil(prediksi, budget)
        item["label"] = {
            "di_bawah": "Di bawah budget", "sesuai": "Sesuai budget",
            "di_atas": "Di atas budget",
        }[item["posisi"]]
        item["spesifikasi"] = spek
        kunci = (
            item["spesifikasi"]["luas_m2"],
            item["spesifikasi"]["jumlah_kamar"],
            item["spesifikasi"]["jumlah_kamar_mandi"],
        )
        if any(
            (o["spesifikasi"]["luas_m2"], o["spesifikasi"]["jumlah_kamar"],
             o["spesifikasi"]["jumlah_kamar_mandi"]) == kunci
            for o in opsi
        ):
            continue
        opsi.append(item)
    hasil["opsi"] = opsi
    return jsonify(hasil)


def _rupiah(x: float) -> str:
    x = int(round(x))
    if x >= 1_000_000_000:
        return f"Rp {x / 1_000_000_000:.2f} Miliar"
    if x >= 1_000_000:
        return f"Rp {x / 1_000_000:.0f} Juta"
    return f"Rp {x:,}".replace(",", ".")


if __name__ == "__main__":
    app.run(host="0.0.0.0", port=int(os.getenv("PORT", "8081")), debug=False)

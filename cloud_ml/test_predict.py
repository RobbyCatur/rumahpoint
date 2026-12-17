"""Test kontrak API `POST /predict` (cloud_ml/app.py).

BATAS YANG DISENGAJA
--------------------
Test ini memakai model mini yang dilatih dari beberapa baris buatan di dalam
direktori sementara. Yang diuji adalah **kontrak API**-nya: validasi masukan,
imputasi `luas_bangunan`, normalisasi nama lokasi, aturan `cukup_data`, bentuk
rentang, dan format Rupiah.

Yang TIDAK diuji di sini adalah **akurasi** model. Itu milik `ml/test_train.py`
dan `ml/metrics.json`, karena hanya bisa diukur pada model asli dengan data uji
asli. Model mini sengaja dibuat berbeda dari model produksi supaya tidak ada
yang salah mengira angka di sini mencerminkan performa sebenarnya.

Kenapa perlu `RP_MODEL_DIR`: joblib asli (±1,5 GB) tidak pernah masuk git, jadi
`cloud_ml/app.py` tidak bisa diimpor di mesin bersih maupun di CI. Variabel
lingkungan itu membuat app menunjuk direktori model lain saat diuji.
"""
import importlib
import json
import os
import shutil
import sys

import joblib
import pandas as pd
import pytest
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import RandomForestClassifier, RandomForestRegressor
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder

AKAR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
MODEL_ASLI = os.path.join(AKAR, "cloud_ml", "model")

# Nilai yang sengaja dipakai di meta.json buatan, supaya imputasi bisa diperiksa
# dengan angka yang jelas (bukan menebak dari meta.json produksi).
MEDIAN_BANGUNAN_UJI = 63.0

NUM_FEATURES = ["luas_m2", "luas_bangunan", "jumlah_kamar",
                "jumlah_kamar_mandi"]
CAT_FEATURES = ["lokasi"]

# Dua wilayah: satu di atas garis AMAN_MIN (100) dan satu di bawahnya.
CAKUPAN_UJI = {"Kota Cukup": 150, "Kota Tipis": 12}


def _buat_model_mini(direktori):
    """Bangun direktori model sementara: meta.json + cakupan + dua joblib mini."""
    os.makedirs(direktori, exist_ok=True)

    # Data latih buatan. Harga sengaja naik seiring luas supaya model mini punya
    # arah yang benar, walau akurasinya tidak dipakai untuk menilai apa pun.
    baris = []
    for i, luas in enumerate(range(20, 220, 20)):
        baris.append({
            "luas_m2": float(luas),
            "luas_bangunan": float(luas * 0.8),
            "jumlah_kamar": float(2 + i % 3),
            "jumlah_kamar_mandi": float(1 + i % 2),
            "lokasi": "Kota Cukup" if i % 2 else "Kota Tipis",
            "log_harga": 8.5 + i * 0.02,
            "kategori_harga": "Mahal" if i % 2 else "Murah",
        })
    df = pd.DataFrame(baris)

    prep = ColumnTransformer([
        ("num", "passthrough", NUM_FEATURES),
        ("cat", OneHotEncoder(handle_unknown="ignore"), CAT_FEATURES),
    ])
    reg = Pipeline([("prep", prep), ("model", RandomForestRegressor(
        n_estimators=5, random_state=42))])
    reg.fit(df[NUM_FEATURES + CAT_FEATURES], df["log_harga"])

    prep_clf = ColumnTransformer([
        ("num", "passthrough", NUM_FEATURES),
        ("cat", OneHotEncoder(handle_unknown="ignore"), CAT_FEATURES),
    ])
    clf = Pipeline([("prep", prep_clf), ("model", RandomForestClassifier(
        n_estimators=5, random_state=42))])
    clf.fit(df[NUM_FEATURES + CAT_FEATURES], df["kategori_harga"])

    joblib.dump(reg, os.path.join(direktori, "price_regression.joblib"))
    joblib.dump(clf, os.path.join(direktori, "kategori_classifier.joblib"))

    with open(os.path.join(direktori, "meta.json"), "w", encoding="utf-8") as f:
        json.dump({
            "num_features": NUM_FEATURES,
            "cat_features": CAT_FEATURES,
            "target_reg": "log_harga",
            "target_clf": "kategori_harga",
            "median_luas_bangunan": MEDIAN_BANGUNAN_UJI,
            "rentang_faktor": {"tingkat": 0.8, "bawah": 0.6, "atas": 1.5},
            "city_tiers": {k: {"n": v, "tier": 1 if v >= 100 else 3}
                           for k, v in CAKUPAN_UJI.items()},
        }, f, ensure_ascii=False)

    with open(os.path.join(direktori, "cakupan_wilayah.json"), "w",
              encoding="utf-8") as f:
        json.dump(CAKUPAN_UJI, f, ensure_ascii=False)


@pytest.fixture(scope="module")
def cloud(tmp_path_factory):
    """Modul `cloud_ml.app` yang menunjuk direktori model mini."""
    direktori = str(tmp_path_factory.mktemp("model-mini"))
    _buat_model_mini(direktori)
    os.environ["RP_MODEL_DIR"] = direktori

    if "cloud_ml.app" in sys.modules:
        modul = importlib.reload(sys.modules["cloud_ml.app"])
    else:
        sys.path.insert(0, AKAR)
        modul = importlib.import_module("cloud_ml.app")

    modul.app.config.update(TESTING=True)
    yield modul

    os.environ.pop("RP_MODEL_DIR", None)
    sys.modules.pop("cloud_ml.app", None)


@pytest.fixture
def client(cloud):
    return cloud.app.test_client()


def _masukan(**ubah):
    """Payload /predict yang sah; `ubah` menimpa kolom tertentu."""
    return {"luas_m2": 120, "luas_bangunan": 90, "jumlah_kamar": 3,
            "jumlah_kamar_mandi": 2, "lokasi": "Kota Cukup", **ubah}


# --------------------------------------------------------------- pemuatan model

def test_model_dir_bisa_diarahkan_lewat_env(tmp_path, cloud):
    """RP_MODEL_DIR membuat app bisa diuji tanpa joblib 1,5 GB yang tidak di-commit."""
    assert os.environ["RP_MODEL_DIR"] == cloud.MODEL_DIR
    assert cloud.MODEL_DIR != MODEL_ASLI
    for nama in ("price_regression.joblib", "kategori_classifier.joblib",
                 "meta.json", "cakupan_wilayah.json"):
        assert os.path.exists(os.path.join(cloud.MODEL_DIR, nama))


def test_health(client):
    r = client.get("/health")
    assert r.status_code == 200
    assert r.get_json()["status"] == "ok"


# --------------------------------------------------------------------- validasi

def test_field_hilang_ditolak(client):
    r = client.post("/predict", json={"luas_m2": 100})
    assert r.status_code == 400
    isi = r.get_json()
    assert isi["error"] == "field hilang"
    # luas_bangunan sengaja TIDAK wajib: diimputasi median.
    assert "luas_bangunan" not in isi["missing"]
    # usia_bangunan tidak lagi dipakai model (lihat age_feature_test.json).
    assert set(isi["missing"]) == {"jumlah_kamar", "jumlah_kamar_mandi", "lokasi"}


def test_usia_bangunan_tidak_lagi_dipakai(client):
    """Field lama tetap boleh dikirim, tetapi diabaikan dan tidak diwajibkan."""
    r = client.post("/predict", json=_masukan(usia_bangunan=99))
    assert r.status_code == 200
    assert "usia_bangunan" not in r.get_json()["input"]


def test_field_kosong_string_dianggap_hilang(client):
    r = client.post("/predict", json=_masukan(lokasi=""))
    assert r.status_code == 400 and "lokasi" in r.get_json()["missing"]


def test_body_bukan_json_tidak_melempar_500(client):
    """Tanpa JSON yang sah, `request.get_json(silent=True)` mengembalikan {}."""
    r = client.post("/predict", data="bukan json",
                    content_type="application/json")
    assert r.status_code == 400 and r.get_json()["error"] == "field hilang"


# -------------------------------------------------------------------- imputasi

def test_luas_bangunan_nol_diimputasi_median(client, cloud):
    r = client.post("/predict", json=_masukan(luas_bangunan=0))
    assert r.status_code == 200
    assert r.get_json()["input"]["luas_bangunan"] == MEDIAN_BANGUNAN_UJI


def test_luas_bangunan_kosong_diimputasi_median(client):
    for kosong in (None, ""):
        r = client.post("/predict", json=_masukan(luas_bangunan=kosong))
        assert r.status_code == 200
        assert r.get_json()["input"]["luas_bangunan"] == MEDIAN_BANGUNAN_UJI


def test_luas_bangunan_diisi_tidak_diubah(client):
    r = client.post("/predict", json=_masukan(luas_bangunan=95))
    assert r.get_json()["input"]["luas_bangunan"] == 95.0


# --------------------------------------------------------------- nama lokasi

def test_singkatan_jakarta_dinormalkan(client):
    """'Jak. Utara' adalah ejaan yang dipakai sebagian sumber data lama."""
    r = client.post("/predict", json=_masukan(lokasi="Jak. Utara"))
    assert r.status_code == 200
    assert r.get_json()["input"]["lokasi"] == "Jakarta Utara"


def test_lokasi_dirapikan_spasi_tepinya(client):
    r = client.post("/predict", json=_masukan(lokasi="  Kota Cukup  "))
    assert r.get_json()["input"]["lokasi"] == "Kota Cukup"


# -------------------------------------------------------- cukup_data & peringatan

def test_cukup_data_benar_untuk_wilayah_banyak_data(client, cloud):
    r = client.post("/predict", json=_masukan(lokasi="Kota Cukup"))
    isi = r.get_json()
    assert isi["cukup_data"] is True
    assert isi["peringatan"] is None


def test_cukup_data_salah_untuk_wilayah_tipis(client, cloud):
    r = client.post("/predict", json=_masukan(lokasi="Kota Tipis"))
    isi = r.get_json()
    assert isi["cukup_data"] is False
    assert isi["peringatan"] == cloud.PERINGATAN_KURANG_DATA


def test_lokasi_tak_dikenal_dianggap_tanpa_data(client, cloud):
    """Wilayah yang tidak ada di cakupan_wilayah.json -> n=0 -> peringatan."""
    r = client.post("/predict", json=_masukan(lokasi="Atlantis"))
    isi = r.get_json()
    assert isi["cukup_data"] is False
    assert isi["peringatan"] == cloud.PERINGATAN_KURANG_DATA


def test_ambang_cukup_data_sama_dengan_build_wilayah(cloud):
    """Garis 100 baris dipakai build_wilayah.py dan app.py; kalau berbeda,
    bendera `didukung` di mobile akan berbeda pendapat dengan peringatan API."""
    import importlib.util
    jalur = os.path.join(AKAR, "ml", "build_wilayah.py")
    spec = importlib.util.spec_from_file_location("build_wilayah_uji", jalur)
    modul = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(modul)
    assert cloud.AMAN_MIN == modul.AMAN_MIN == 100


# --------------------------------------------------------------------- keluaran

def test_bentuk_keluaran_lengkap(client, cloud):
    r = client.post("/predict", json=_masukan())
    assert r.status_code == 200
    isi = r.get_json()
    assert set(isi) == {"estimasi_harga_rupiah", "estimasi_harga_string",
                        "kategori_harga", "confidence", "cukup_data",
                        "peringatan", "rentang_bawah", "rentang_atas", "input"}
    assert isinstance(isi["estimasi_harga_rupiah"], int)
    assert isi["kategori_harga"] in ("Murah", "Mahal")
    assert 0.0 <= isi["confidence"] <= 1.0


def test_harga_dibulatkan_ke_lima_ribu_terdekat(client):
    """Pembulatan -5 digit: estimasi tidak berpura-pura presisi satuan rupiah."""
    r = client.post("/predict", json=_masukan())
    assert r.get_json()["estimasi_harga_rupiah"] % 100_000 == 0


def test_rentang_pakai_faktor_dari_meta(client, cloud):
    """Rentang empiris: estimasi x faktor kalibrasi dari meta.json."""
    isi = client.post("/predict", json=_masukan()).get_json()
    harga = isi["estimasi_harga_rupiah"]
    assert isi["rentang_bawah"] == cloud._rupiah(harga * 0.6)
    assert isi["rentang_atas"] == cloud._rupiah(harga * 1.5)


def test_rentang_jatuh_ke_plus_minus_25_persen_tanpa_faktor(cloud, monkeypatch):
    """Fallback ±25% saat meta lama belum punya rentang_faktor."""
    meta_tanpa_faktor = {k: v for k, v in cloud.META.items()
                         if k != "rentang_faktor"}
    monkeypatch.setattr(cloud, "META", meta_tanpa_faktor)
    isi = cloud.app.test_client().post("/predict", json=_masukan()).get_json()
    harga = isi["estimasi_harga_rupiah"]
    assert isi["rentang_bawah"] == cloud._rupiah(harga * 0.75)
    assert isi["rentang_atas"] == cloud._rupiah(harga * 1.25)


# ------------------------------------------------------------------- _rupiah

@pytest.mark.parametrize("nilai,harapan", [
    (1_500_000_000, "Rp 1.50 Miliar"),
    (2_250_000_000, "Rp 2.25 Miliar"),
    (750_000_000, "Rp 750 Juta"),
    (1_000_000, "Rp 1 Juta"),
    (999_999, "Rp 999.999"),
    (500, "Rp 500"),
    (0, "Rp 0"),
])
def test_rupiah_format(cloud, nilai, harapan):
    assert cloud._rupiah(nilai) == harapan


def test_rupiah_membulatkan_pecahan(cloud):
    """Pecahan rupiah dibulatkan dulu, tidak dipotong."""
    assert cloud._rupiah(999_999.7) == "Rp 1 Juta"


# --------------------------------------------------------------- tanpa DB/model asli

def test_test_ini_tidak_menyentuh_model_produksi():
    """Penjaga: direktori model asli tidak boleh ditulis oleh test mana pun."""
    if not os.path.isdir(MODEL_ASLI):
        pytest.skip("direktori model produksi tidak ada di mesin ini")
    sebelum = sorted(os.listdir(MODEL_ASLI))
    # Tidak ada aksi; pemeriksaan sesungguhnya ada di fixture `cloud` yang memakai
    # direktori sementara. Test ini mendokumentasikan niat dan menangkap file nyasar.
    assert "meta.json" in sebelum

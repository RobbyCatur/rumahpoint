"""Uji unit preprocessing ml/train.py.

Jalankan: pytest ml/test_train.py -q

Modul ini sengaja tidak memuat model dan tidak menyentuh cloud_ml/model/ maupun
ml/metrics.json. Yang diuji hanya aturan pembersihan yang menentukan isi data latih.
"""
import os
import sys

import numpy as np
import pandas as pd
import pytest

BASE = os.path.dirname(os.path.abspath(__file__))
if BASE not in sys.path:
    sys.path.insert(0, BASE)

import train  # noqa: E402

KOLOM = ["sumber", "lokasi", "luas_m2", "luas_bangunan", "jumlah_kamar",
         "jumlah_kamar_mandi", "usia_bangunan", "harga"]


# ------------------------------------------------------------------ _first_number

@pytest.mark.parametrize("teks,harapan", [
    ("68.0 m2", 68.0),
    (" 45m2 ", 45.0),
    ("122", 122.0),
    ("1,5", 1.5),
])
def test_first_number_string_satuan(teks, harapan):
    assert train._first_number(teks) == harapan


@pytest.mark.parametrize("nilai", [None, "", np.nan])
def test_first_number_kosong_jadi_nan(nilai):
    assert np.isnan(train._first_number(nilai))


def test_first_number_numerik_apa_adanya():
    assert train._first_number(122) == 122.0
    assert train._first_number(142.8) == 142.8


def test_first_number_ribuan_tak_ambigu():
    """Dua kelompok ribuan ke atas dibaca utuh, bukan dipotong di titik pertama."""
    assert train._first_number("5.750.000.000") == 5_750_000_000.0
    assert train._first_number("1.600.000,5") == 1_600_000.5
    assert train._first_number("Rp 1.250.000") == 1_250_000.0


def test_first_number_ribuan_satu_kelompok_tetap_ambigu():
    """'1.600' bisa berarti 1600 atau 1,6. Sengaja dibiarkan 1,6 seperti perilaku lama.

    Kalau suatu hari aturan ini diubah, ubah bersama `first_number` di
    database/seed.py dan perbarui test ini sebagai dokumentasi keputusan.
    """
    assert train._first_number("1.600 m") == 1.6


# ------------------------------------------------------------------ city_tier

@pytest.mark.parametrize("n,harapan", [(0, 3), (24, 3), (25, 2), (99, 2), (100, 1), (150, 1)])
def test_city_tier_batas(n, harapan):
    """Batas 25 dan 100 dikunci: keduanya dipakai di build_wilayah.py dan cloud_ml/app.py."""
    assert train.city_tier(n) == harapan


# ------------------------------------------------------------------ _kanonik

def test_kanonik_menambah_prefix_kabupaten(monkeypatch):
    monkeypatch.setattr(train, "_nama_aset", lambda: {"Kabupaten Sidoarjo"})
    hasil = train._kanonik(pd.Series(["Sidoarjo"]))
    assert hasil.tolist() == ["Kabupaten Sidoarjo"]


def test_kanonik_mempertahankan_nama_aset(monkeypatch):
    monkeypatch.setattr(train, "_nama_aset", lambda: {"Jakarta Utara", "Kabupaten Sidoarjo"})
    hasil = train._kanonik(pd.Series(["Jakarta Utara"]))
    assert hasil.tolist() == ["Jakarta Utara"]


def test_kanonik_nama_tak_dikenal_dibiarkan(monkeypatch):
    monkeypatch.setattr(train, "_nama_aset", lambda: {"Kabupaten Sidoarjo"})
    hasil = train._kanonik(pd.Series(["Lorong Antah Berantah"]))
    assert hasil.tolist() == ["Lorong Antah Berantah"]


# ------------------------------------------------------------------ load_and_clean

def _siapkan(tmp_path, monkeypatch, baris):
    """Tulis CSV sementara lalu arahkan train ke sana (DB sengaja tidak ada)."""
    csv_path = tmp_path / "union.csv"
    pd.DataFrame(baris, columns=KOLOM).to_csv(csv_path, index=False)
    monkeypatch.setattr(train, "CSV", str(csv_path))
    monkeypatch.setattr(train, "DB", str(tmp_path / "tidak-ada.db"))
    monkeypatch.setattr(train, "_nama_aset", lambda: set())


def _baris(lokasi, luas_m2, harga, lb=None, kamar=2, km=2, usia=None, sumber="uji"):
    return dict(sumber=sumber, lokasi=lokasi, luas_m2=luas_m2, luas_bangunan=lb,
                jumlah_kamar=kamar, jumlah_kamar_mandi=km, usia_bangunan=usia, harga=harga)


def test_load_and_clean_membuang_luas_tanah_terlalu_kecil(tmp_path, monkeypatch):
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 5, 500_000_000),      # < MIN_LUAS_TANAH -> buang
        _baris("Kota A", 100, 500_000_000),    # sah
    ])
    df, _ = train.load_and_clean()
    assert len(df) == 1
    assert df["luas_m2"].tolist() == [100.0]


def test_load_and_clean_membuang_harga_per_m2_mustahil(tmp_path, monkeypatch):
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 100, 1e12),           # 1e10 per m2 -> buang
        _baris("Kota A", 100, 500_000_000),    # 5e6 per m2 -> sah
    ])
    df, _ = train.load_and_clean()
    assert len(df) == 1
    assert df["harga"].tolist() == [500_000_000.0]


def test_load_and_clean_membuang_harga_nol(tmp_path, monkeypatch):
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 100, 0),
        _baris("Kota A", 100, 500_000_000),
    ])
    df, _ = train.load_and_clean()
    assert len(df) == 1


def test_load_and_clean_imputasi_median(tmp_path, monkeypatch):
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 100, 500_000_000, lb=60),
        _baris("Kota A", 120, 600_000_000, lb=90),
        _baris("Kota A", 140, 700_000_000, lb=None),
    ])
    df, medians = train.load_and_clean()
    assert medians["median_luas_bangunan"] == 75.0
    assert df["luas_bangunan"].notna().all()
    assert 75.0 in df["luas_bangunan"].tolist()


def test_load_and_clean_kategori_dihitung_per_kota(tmp_path, monkeypatch):
    """Median dihitung per kota kanonik, bukan median global.

    Kota A: 300 jt & 900 jt -> median 600 jt -> 300 jt 'Murah', 900 jt 'Mahal'.
    Kota B: 2 M & 4 M      -> median 3 M   -> 2 M 'Murah', 4 M 'Mahal'.
    """
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 100, 300_000_000),
        _baris("Kota A", 100, 900_000_000),
        _baris("Kota B", 100, 2_000_000_000),
        _baris("Kota B", 100, 4_000_000_000),
    ])
    df, _ = train.load_and_clean()
    pasangan = dict(zip(df["harga"], df["kategori_harga"]))
    assert pasangan[300_000_000] == "Murah"
    assert pasangan[900_000_000] == "Mahal"
    assert pasangan[2_000_000_000] == "Murah"
    assert pasangan[4_000_000_000] == "Mahal"


def test_load_and_clean_log_harga(tmp_path, monkeypatch):
    _siapkan(tmp_path, monkeypatch, [_baris("Kota A", 100, 1_000_000_000)])
    df, _ = train.load_and_clean()
    assert df["log_harga"].iloc[0] == pytest.approx(9.0)


def test_load_and_clean_tidak_lagi_memakai_usia(tmp_path, monkeypatch):
    """Usia bukan fitur model (keputusan 17 Nov 2026), jadi tidak diimputasi.

    Kolomnya tetap ada di CSV/DB sebagai data historis; yang berubah hanya
    daftar fitur dan median yang ditulis ke meta.json untuk cloud.
    """
    _siapkan(tmp_path, monkeypatch, [
        _baris("Kota A", 100, 500_000_000, usia=5),
        _baris("Kota A", 100, 600_000_000, usia=15),
        _baris("Kota A", 100, 700_000_000, usia=None),
    ])
    df, medians = train.load_and_clean()
    assert "median_usia_bangunan" not in medians
    assert "usia_bangunan" not in train.NUM_FEATURES
    assert len(df) == 3

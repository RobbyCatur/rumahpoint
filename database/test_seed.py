"""Test aturan data di `database/seed.py`.

Kenapa berkas ini ada padahal `ml/test_train.py` sudah menguji hal serupa:
`seed.py` dan `ml/train.py` memuat **dua salinan terpisah** dari aturan yang sama
(`first_number`/`_first_number`, `MIN_LUAS_TANAH`, `MAKS_HARGA_PER_M2`). Kalau
salah satunya diubah dan yang lain tidak, tidak ada yang menangkapnya — data akan
masuk DB dengan satu tafsiran lalu dibuang saat latih dengan tafsiran lain.

Test paritas di bawah adalah inti berkas ini: memastikan kedua salinan tetap
sepakat, bukan hanya bahwa masing-masing benar sendiri-sendiri.
"""
import datetime
import os
import sys

import pytest

AKAR = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
for jalur in (AKAR, os.path.join(AKAR, "database"), os.path.join(AKAR, "ml")):
    if jalur not in sys.path:
        sys.path.insert(0, jalur)

import seed  # noqa: E402
import train  # noqa: E402


# --------------------------------------------------------------- first_number

@pytest.mark.parametrize("masukan,harapan", [
    ("68.0 m2", 68.0),
    ("LT 120 / LB 90", 120.0),
    ("1,5", 1.5),               # koma desimal gaya Indonesia
    ("142.8", 142.8),           # titik desimal gaya sumber scraping
    ("-5", -5.0),
    (150, 150.0),
    (0.5, 0.5),
])
def test_first_number_angka_biasa(masukan, harapan):
    assert seed.first_number(masukan) == harapan


@pytest.mark.parametrize("masukan", [None, ""])
def test_first_number_kosong_jadi_none(masukan):
    assert seed.first_number(masukan) is None


@pytest.mark.parametrize("masukan", ["tidak ada angka", "m²", "-", "n/a"])
def test_first_number_tanpa_angka_jadi_none(masukan):
    assert seed.first_number(masukan) is None


def test_first_number_m2_mengambil_digit_satuan():
    """'m2' tetap menghasilkan 2 — parser mengambil angka pertama, bukan menebak maksud."""
    assert seed.first_number("m2") == 2.0


@pytest.mark.parametrize("masukan,harapan", [
    ("5.750.000.000", 5_750_000_000.0),
    ("1.600.000", 1_600_000.0),
    ("1.600.000,5", 1_600_000.5),
    ("Rp 1.250.000.000", 1_250_000_000.0),
])
def test_first_number_ribuan_dibaca_utuh(masukan, harapan):
    assert seed.first_number(masukan) == harapan


@pytest.mark.parametrize("masukan", ["1.600", "1.600 m2"])
def test_first_number_satu_kelompok_ribuan_tetap_ambigu(masukan):
    """Keputusan sadar: '1.600' sendirian bisa 1600 atau 1,6.

    Ambang `{2,}` dipilih supaya perilaku lama tidak berubah untuk data yang sudah
    ada. Yang menangkap salah ketik pada formulir admin adalah pemeriksaan rentang
    (luas < 10 m2 ditolak), bukan parser ini.
    """
    assert seed.first_number(masukan) == 1.6


def test_to_int_membulatkan_ke_bawah():
    assert seed.to_int("3.9 kamar") == 3
    assert seed.to_int("4") == 4
    assert seed.to_int(None) is None


# ------------------------------------------------------------------- paritas

def test_first_number_seed_dan_train_sepakat():
    """Dua salinan aturan parser harus memberi hasil identik.

    Kalau test ini gagal, berarti salah satu berkas diubah tanpa yang lain. Akibat
    nyatanya: baris masuk DB dengan nilai X lalu dibuang saat latih karena train
    membaca Y.
    """
    contoh = [
        "68.0 m2", "LT 120 / LB 90", "1,5", "142.8", "-5", "150", "0.5",
        "5.750.000.000", "1.600.000", "1.600.000,5", "Rp 1.250.000.000",
        "1.600", "1.600 m2", "tidak ada angka", "m²", "-", "n/a", "",
    ]
    berbeda = []
    for teks in contoh:
        a, b = seed.first_number(teks), train._first_number(teks)
        # Keduanya memakai NaN/None untuk "tidak ada angka" — samakan dulu.
        a_kosong = a is None or (isinstance(a, float) and a != a)
        b_kosong = b is None or (isinstance(b, float) and b != b)
        if a_kosong and b_kosong:
            continue
        if a != b:
            berbeda.append((teks, a, b))
    assert not berbeda, f"seed.py dan train.py berbeda untuk: {berbeda}"


def test_batas_kewarasan_seed_dan_train_sepakat():
    """Garis yang sama harus dipakai di kedua tempat.

    Kalau `seed.py` menyimpan baris yang `train.py` buang (atau sebaliknya), panel
    admin bisa menerima data yang diam-diam hilang saat pelatihan berikutnya.
    """
    assert seed.MIN_LUAS_TANAH == train.MIN_LUAS_TANAH == 10
    assert seed.MAKS_HARGA_PER_M2 == train.MAKS_HARGA_PER_M2 == 1e8


# ------------------------------------------------------------------- kanonik

def test_kanonik_mempertahankan_nama_yang_ada_di_aset():
    aset = {"Malang", "Kabupaten Malang", "Surabaya"}
    assert seed.kanonik("Malang", aset) == "Malang"
    assert seed.kanonik("Surabaya", aset) == "Surabaya"


def test_kanonik_menambah_prefix_kabupaten():
    aset = {"Kabupaten Sidoarjo", "Surabaya"}
    assert seed.kanonik("Sidoarjo", aset) == "Kabupaten Sidoarjo"


def test_kanonik_nama_tak_dikenal_dibiarkan():
    """Ejaan yang tidak ada di aset disimpan apa adanya, bukan ditebak."""
    aset = {"Malang"}
    assert seed.kanonik("Atlantis", aset) == "Atlantis"


def test_kanonik_tidak_menimpa_entitas_telanjang():
    """Bila aset punya 'Malang' DAN 'Kabupaten Malang', keduanya tetap terpisah.

    Menggabungkannya akan mencampur dua wilayah berbeda; ini sengaja tidak dilakukan.
    """
    aset = {"Malang", "Kabupaten Malang"}
    assert seed.kanonik("Malang", aset) == "Malang"
    assert seed.kanonik("Kabupaten Malang", aset) == "Kabupaten Malang"


# --------------------------------------------------------- normalisasi usia

def test_normalisasi_usia_tahun_jadi_umur():
    tahun_ini = datetime.date.today().year
    umur, dikonversi = seed.normalisasi_usia(2010)
    assert dikonversi is True
    assert umur == tahun_ini - 2010


def test_normalisasi_usia_umur_dibiarkan():
    for umur_masuk in (0, 5, 50, 126):
        umur, dikonversi = seed.normalisasi_usia(umur_masuk)
        assert umur == umur_masuk and dikonversi is False


def test_normalisasi_usia_mustahil_dikosongkan():
    """Placeholder seperti 1111 atau 99999 tidak masuk akal sebagai tahun maupun umur."""
    for mustahil in (1899, 999, 1111, 99999, -1):
        umur, dikonversi = seed.normalisasi_usia(mustahil)
        assert umur is None and dikonversi is False


def test_normalisasi_usia_none_tetap_none():
    assert seed.normalisasi_usia(None) == (None, False)


def test_batas_usia_mengikuti_tahun_berjalan():
    """MAKS_UMUR dihitung dari tahun berjalan, bukan angka mati, supaya tidak basi."""
    tahun_ini = datetime.date.today().year
    assert seed.TAHUN_ACUAN == tahun_ini
    assert seed.MAKS_UMUR == tahun_ini - 1900

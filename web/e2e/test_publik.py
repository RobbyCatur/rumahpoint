"""Test E2E halaman publik yang menampilkan hasil model.

Fokus berkas ini adalah **sisi "ML tampil"**: apakah angka dan visualisasi hasil
pelatihan benar-benar sampai ke pembaca. Yang diuji di sini sengaja bukan
komputasi model (itu milik `ml/test_train.py`) melainkan:

1. halaman benar-benar terbuka di browser (bukan 500),
2. angka di halaman cocok dengan `web/static/dokumentasi/dokumentasi.json`,
3. berkas grafik benar-benar ter-*load* (bukan 404 yang lolos dari cek string),
4. navigasi bekerja lewat klik.

Poin 2 adalah alasan utama Selenium dipakai. Repo ini pernah menyimpan angka lama
(R² 0,85 / akurasi 93,3 %) di UI setelah model berubah, dan test ini menangkap
kejadian itu: halaman dibandingkan dengan JSON, bukan dengan angka yang ditulis
ulang di test.
"""
import json
import os

import pytest
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import WebDriverWait

pytestmark = pytest.mark.e2e

AKAR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
DOK_JSON = os.path.join(AKAR, "web", "static", "dokumentasi", "dokumentasi.json")


def _desimal(nilai, digit=4):
    """Tiruan filter `desimal` di web/app.py: koma desimal, bukan titik."""
    return f"{float(nilai):.{digit}f}".replace(".", ",")


def _persen(nilai, digit=2):
    """Tiruan filter `persen` di web/app.py: dikali 100 dan diberi tanda persen."""
    return _desimal(float(nilai) * 100, digit) + "%"


@pytest.fixture(scope="module")
def dokumen():
    with open(DOK_JSON, encoding="utf-8") as f:
        return json.load(f)


def _tunggu(driver, syarat, detik=15):
    return WebDriverWait(driver, detik).until(syarat)


# --------------------------------------------------------------------- landing

def test_landing_tampil(driver, server):
    driver.get(server["url"] + "/")
    h1 = _tunggu(driver, EC.presence_of_element_located((By.TAG_NAME, "h1")))
    assert "harga rumah" in h1.text.lower()
    # Navigasi utama ada dan bisa diklik
    nav = driver.find_element(By.CSS_SELECTOR, "nav.site-nav")
    assert nav.is_displayed()
    assert "Dokumentasi model" in nav.text


def test_landing_menampilkan_metrik_model(driver, server, dokumen):
    """Snapshot performa di landing harus memakai angka dari dokumentasi.json."""
    driver.get(server["url"] + "/")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "snapshot-title")))
    teks = driver.find_element(By.TAG_NAME, "body").text
    akurasi = dokumen["ringkasan"]["klasifikasi_bersih"]["accuracy"]
    assert _persen(akurasi) in teks, (
        f"akurasi {_persen(akurasi)}% tidak tampil di landing; "
        "kemungkinan angka lama tertinggal")


# ------------------------------------------------------------------ dokumentasi

def test_dokumentasi_tampil(driver, server):
    driver.get(server["url"] + "/dokumentasi")
    h1 = _tunggu(driver, EC.presence_of_element_located((By.TAG_NAME, "h1")))
    assert "Rumah Point" in h1.text or "Cara" in h1.text


def test_dokumentasi_menampilkan_r2_terkini(driver, server, dokumen):
    """R² di halaman harus sama dengan metrik produksi di dokumentasi.json.

    Ini test yang paling penting: angka 0,85 lama pernah tertinggal di UI.
    Angka ini berada di dalam <details> yang terlipat, jadi test membukanya dulu —
    yang dibuktikan adalah angka itu benar-benar terbaca pembaca, bukan sekadar
    ada di dalam HTML.
    """
    driver.get(server["url"] + "/dokumentasi")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "evaluasi")))
    ringkas = _tunggu(driver, EC.element_to_be_clickable(
        (By.CSS_SELECTOR, "#evaluasi details summary")))
    driver.execute_script("arguments[0].click();", ringkas)
    _tunggu(driver, EC.visibility_of_element_located(
        (By.CSS_SELECTOR, "#evaluasi details .detail-body")))

    r2 = dokumen["ringkasan"]["metrik_produksi_bersih"]["r2"]
    harapan = _desimal(r2, 4)
    teks = driver.find_element(By.CSS_SELECTOR, "#evaluasi details").text
    assert harapan in teks, (
        f"R² {harapan} tidak tampil di /dokumentasi; "
        f"halaman mungkin masih memuat angka lama")


def test_dokumentasi_menampilkan_akurasi_terkini(driver, server, dokumen):
    driver.get(server["url"] + "/dokumentasi")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "evaluasi")))
    teks = driver.find_element(By.TAG_NAME, "body").text
    akurasi = dokumen["ringkasan"]["klasifikasi_bersih"]["accuracy"]
    assert _persen(akurasi) in teks


def test_dokumentasi_menampilkan_jumlah_data_uji(driver, server, dokumen):
    driver.get(server["url"] + "/dokumentasi")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "evaluasi")))
    teks = driver.find_element(By.TAG_NAME, "body").text
    uji = dokumen["evaluasi_jujur"]["uji_bersih"]
    # Format ribuan gaya Indonesia: 12.897
    assert f"{uji:,}".replace(",", ".") in teks


def test_grafik_benar_benar_terload(driver, server):
    """Cek `naturalWidth`, bukan sekadar keberadaan tag <img>.

    Tag <img> dengan src 404 tetap ada di DOM; yang membedakan adalah lebarnya nol.
    Grafik memakai `loading="lazy"`, jadi tiap gambar harus digulir ke tampilan dulu
    sebelum browser memuatnya — kalau tidak, test akan gagal palsu.
    """
    driver.get(server["url"] + "/dokumentasi")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "visualisasi")))
    gambar = driver.find_elements(By.CSS_SELECTOR, ".figure-card img")
    assert len(gambar) >= 5, f"hanya {len(gambar)} grafik di halaman"

    # Gulir semua ke tampilan dulu: grafik memakai `loading="lazy"`, jadi browser
    # baru memintanya saat masuk viewport.
    driver.execute_script(
        "document.querySelectorAll('.figure-card img')"
        ".forEach(function (i) { i.scrollIntoView({block: 'center'}); });")

    rusak = []
    for g in gambar:
        try:
            _tunggu(driver, lambda d, el=g: d.execute_script(
                "return arguments[0].complete && arguments[0].naturalWidth > 0;",
                el), detik=15)
        except Exception:
            rusak.append(g.get_attribute("src"))
    assert not rusak, f"grafik gagal dimuat: {rusak}"


def test_daftar_isi_menunjuk_section_yang_ada(driver, server):
    """Tautan daftar isi tidak boleh menunjuk id yang tidak ada (tautan mati)."""
    driver.get(server["url"] + "/dokumentasi")
    toc = _tunggu(driver, EC.presence_of_element_located((By.CSS_SELECTOR, ".doc-toc")))
    tautan = toc.find_elements(By.CSS_SELECTOR, "a[href^='#']")
    assert tautan, "daftar isi kosong"
    hilang = []
    for a in tautan:
        target = a.get_attribute("href").split("#")[-1]
        if not target:
            continue
        if not driver.find_elements(By.ID, target):
            hilang.append(target)
    assert not hilang, f"daftar isi menunjuk section yang tidak ada: {hilang}"


# ---------------------------------------------------------------- perbandingan

def test_perbandingan_tampil(driver, server):
    driver.get(server["url"] + "/dokumentasi/perbandingan")
    h1 = _tunggu(driver, EC.presence_of_element_located((By.TAG_NAME, "h1")))
    assert h1.text.strip()


def test_perbandingan_menyebut_pemenang_random_forest(driver, server):
    driver.get(server["url"] + "/dokumentasi/perbandingan")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "pemenang")))
    teks = driver.find_element(By.ID, "pemenang").text
    assert "Random Forest" in teks, "halaman pemenang tidak menyebut Random Forest"


def test_perbandingan_memuat_tabel_hasil(driver, server):
    driver.get(server["url"] + "/dokumentasi/perbandingan")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "model-harga")))
    tabel = driver.find_elements(By.CSS_SELECTOR, "#model-harga table")
    assert tabel, "tabel hasil model harga tidak ada"


# ------------------------------------------------------------------- navigasi

def test_navigasi_lewat_klik_bukan_url_langsung(driver, server):
    """Memastikan tautan nav benar-benar bekerja, bukan hanya rute yang hidup."""
    driver.get(server["url"] + "/")
    tautan = _tunggu(driver, EC.element_to_be_clickable(
        (By.CSS_SELECTOR, "nav.site-nav a[href*='dokumentasi']")))
    tautan.click()
    _tunggu(driver, EC.presence_of_element_located((By.ID, "evaluasi")))
    assert "/dokumentasi" in driver.current_url

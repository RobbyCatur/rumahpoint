"""Test E2E panel admin: alur yang menyentuh data latih.

Panel admin adalah pintu masuk data ke model, jadi yang diuji di sini adalah
kesinambungan "data masuk -> tampil di tabel -> bisa dihapus". Test ini juga
mengunci perilaku yang diperbaiki di PR #25: penolakan input tidak sah harus
tampil sebagai banner di formulir, bukan JSON mentah di tab browser.

DB yang dipakai adalah DB sementara hasil migrasi (lihat `conftest.py`), bukan
`database/properti.db`. Fixture `server` menolak berjalan bila menunjuk berkas itu.
"""
import pytest
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import Select, WebDriverWait

from conftest import masuk_admin

pytestmark = pytest.mark.e2e


def _tunggu(driver, syarat, detik=15):
    return WebDriverWait(driver, detik).until(syarat)


def _isi_form(driver, **nilai):
    """Isi formulir tambah data latih. `lokasi` dipilih lewat Select."""
    bawaan = {"luas_m2": "120", "luas_bangunan": "90", "jumlah_kamar": "3",
              "jumlah_kamar_mandi": "2", "usia_bangunan": "5",
              "harga": "900000000", "lokasi": "Bekasi"}
    bawaan.update(nilai)
    for kunci, isi in bawaan.items():
        elemen = driver.find_element(By.ID, kunci)
        if elemen.tag_name == "select":
            Select(elemen).select_by_visible_text(isi)
        else:
            elemen.clear()
            elemen.send_keys(isi)


def _klik(driver, elemen):
    """Klik seperti pengguna, setelah menggulir elemen ke tengah viewport.

    Header situs bersifat `position: sticky` dengan z-index di atas konten, jadi klik
    biasa bisa tertutup header saat halaman baru saja digulir.
    """
    driver.execute_script(
        "arguments[0].scrollIntoView({block: 'center'});", elemen)
    WebDriverWait(driver, 10).until(
        lambda d: d.execute_script(
            "const r = arguments[0].getBoundingClientRect();"
            "return r.top >= 0 && r.bottom <= window.innerHeight;", elemen))
    elemen.click()


def _kirim(driver):
    _klik(driver, driver.find_element(
        By.CSS_SELECTOR, ".form-card button[type='submit']"))


def _jumlah_baris(driver):
    return len(driver.find_elements(By.CSS_SELECTOR, ".admin-table tbody tr"))


# --------------------------------------------------------------------- guard

def test_admin_tanpa_sesi_dialihkan_ke_login(driver, server):
    driver.get(server["url"] + "/admin")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "password")))
    assert "/admin/login" in driver.current_url


def test_login_salah_menampilkan_pesan(driver, server):
    driver.get(server["url"] + "/admin/login")
    driver.find_element(By.ID, "password").send_keys("sandi-yang-salah")
    _klik(driver, driver.find_element(By.CSS_SELECTOR, "button[type='submit']"))
    banner = _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".callout--danger")))
    assert "salah" in banner.text.lower()
    assert "/admin/login" in driver.current_url


def test_login_benar_masuk_dashboard(driver, server):
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))
    assert driver.current_url.rstrip("/").endswith("/admin")
    assert "Tambah data latih" in driver.find_element(By.ID, "form-title").text


# ------------------------------------------------------------------ tambah data

def test_tambah_data_latih_muncul_di_tabel(driver, server):
    """Data yang diisi lewat formulir harus langsung terlihat di tabel terbaru."""
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))
    sebelum = _jumlah_baris(driver)

    _isi_form(driver, luas_m2="135", harga="1250000000", jumlah_kamar="4")
    _kirim(driver)

    _tunggu(driver, EC.presence_of_element_located((By.ID, "data-title")))
    assert _jumlah_baris(driver) == sebelum + 1

    baris_pertama = driver.find_element(
        By.CSS_SELECTOR, ".admin-table tbody tr").text
    assert "135" in baris_pertama
    assert "1.250.000.000" in baris_pertama or "1.250.000" in baris_pertama


def test_kategori_dihitung_dari_median_kota(driver, server):
    """Baris baru selalu mendapat kategori Murah atau Mahal, tidak kosong."""
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))
    _isi_form(driver, luas_m2="150", harga="1500000000")
    _kirim(driver)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "data-title")))

    baris_pertama = driver.find_element(
        By.CSS_SELECTOR, ".admin-table tbody tr")
    teks = baris_pertama.text
    assert ("Murah" in teks) or ("Mahal" in teks), (
        f"kategori tidak terisi pada baris: {teks!r}")


# ------------------------------------------ penolakan input (mengunci PR #25)

def test_input_tidak_sah_menampilkan_banner_bukan_json(driver, server):
    """Admin yang salah ketik harus melihat halaman panel dengan banner merah.

    Sebelum diperbaiki, server membalas JSON mentah dan seluruh isian hilang.
    """
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))
    sebelum = _jumlah_baris(driver)

    # Browser menormalkan "1.600" menjadi "1.6" pada <input type="number">.
    _isi_form(driver, luas_m2="1.6", harga="900000000")
    _kirim(driver)

    banner = _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".callout--danger")))
    assert "Data belum tersimpan" in banner.text
    assert "minimal 10" in banner.text
    # Halaman tetap halaman panel, bukan respons JSON.
    assert driver.find_element(By.ID, "form-title").is_displayed()
    assert _jumlah_baris(driver) == sebelum, "baris tidak sah tetap tersimpan"


def test_isian_dipertahankan_setelah_ditolak(driver, server):
    """Admin tidak perlu mengetik ulang tujuh kolom hanya karena satu angka salah."""
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))

    _isi_form(driver, luas_m2="1.6", harga="975000000", jumlah_kamar="4")
    _kirim(driver)
    _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".callout--danger")))

    assert driver.find_element(By.ID, "luas_m2").get_attribute("value") == "1.6"
    assert driver.find_element(By.ID, "harga").get_attribute("value") == "975000000"
    assert driver.find_element(By.ID, "jumlah_kamar").get_attribute("value") == "4"
    # Kota yang tadi dipilih tetap terpilih.
    terpilih = Select(driver.find_element(By.ID, "lokasi")).first_selected_option
    assert terpilih.text == "Bekasi"


def test_input_bukan_angka_ditolak_dengan_banner(driver, server):
    """`<input type="number">` menolak huruf di sisi browser; server tetap menjaga.

    Nilai dikirim lewat JS untuk melewati validasi bawaan browser, menirukan
    pemanggil yang mengirim body mentah.
    """
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))

    driver.execute_script("""
        const f = document.querySelector('.form-card form');
        f.querySelector('#luas_m2').value = 'abc';
        f.submit();
    """)
    banner = _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".callout--danger")))
    assert "luas_m2" in banner.text


# -------------------------------------------------------------------- hapus

def test_hapus_baris_lewat_konfirmasi(driver, server):
    """Tombol Hapus memakai confirm(); test menerimanya seperti pengguna."""
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "form-title")))

    _isi_form(driver, luas_m2="777", harga="800000000")
    _kirim(driver)
    _tunggu(driver, EC.presence_of_element_located((By.ID, "data-title")))
    sebelum = _jumlah_baris(driver)
    assert "777" in driver.find_element(
        By.CSS_SELECTOR, ".admin-table tbody tr").text

    _klik(driver, driver.find_element(
        By.CSS_SELECTOR, ".admin-table tbody tr .button-danger"))
    # Terima dialog konfirmasi bawaan browser.
    _tunggu(driver, EC.alert_is_present()).accept()

    _tunggu(driver, EC.presence_of_element_located((By.ID, "data-title")))
    assert _jumlah_baris(driver) == sebelum - 1

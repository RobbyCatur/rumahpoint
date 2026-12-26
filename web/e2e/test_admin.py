"""Test E2E panel admin: alur yang menyentuh data latih.

Panel admin adalah pintu masuk data ke model, jadi yang diuji di sini adalah
kesinambungan "data masuk -> tampil di tabel -> bisa dihapus". Test ini juga
mengunci perilaku yang diperbaiki di PR #25: penolakan input tidak sah harus
tampil sebagai banner di halaman, bukan JSON mentah di tab browser.

UI saat ini memakai daftar `Data Properti` dengan modal Tambah/Ubah/Hapus dan
tabel `.data-table`. DB yang dipakai adalah DB sementara hasil migrasi (lihat
`conftest.py`), bukan `database/properti.db`. Fixture `server` menolak berjalan
bila menunjuk berkas itu.
"""
import time

import pytest
from selenium.webdriver.common.by import By
from selenium.webdriver.support import expected_conditions as EC
from selenium.webdriver.support.ui import Select, WebDriverWait

from conftest import masuk_admin

pytestmark = pytest.mark.e2e

HALAMAN_PROPERTI = "/admin/properti"


def _tunggu(driver, syarat, detik=15):
    """Tunggu kondisi terpenuhi; pada timeout, simpan screenshot untuk debug."""
    try:
        return WebDriverWait(driver, detik).until(syarat)
    except Exception:
        driver.save_screenshot("e2e_timeout.png")
        with open("e2e_timeout.html", "w", encoding="utf8") as f:
            f.write(driver.page_source)
        raise


def _klik(driver, elemen, coba=3):
    """Klik seperti pengguna, dengan retry kecil untuk klik yang mengecoh.

    Header situs bersifat `position: sticky`; klik biasa bisa tertutup header
    saat halaman baru saja digulir, jadi elemen digulir ke tengah viewport dulu.
    Retry menyerap modal yang belum selesai dibuka/animasi pada mesin lambat.
    """
    percobaan = 0
    while True:
        try:
            driver.execute_script(
                "arguments[0].scrollIntoView({block: 'center'});", elemen)
            WebDriverWait(driver, 10).until(
                lambda d: d.execute_script(
                    "const r = arguments[0].getBoundingClientRect();"
                    "return r.top >= 0 && r.bottom <= window.innerHeight;", elemen))
            elemen.click()
            return
        except Exception:
            percobaan += 1
            if percobaan >= coba:
                raise


def _buka_properti(driver, server):
    """Buka daftar properti dan tunggu tombol Tambah Data tampil.

    `.topbar-title` ada di seluruh halaman admin, jadi penanda navigasi yang
    dipakai adalah tombol modal Tambah yang hanya ada di halaman properti.
    """
    driver.get(server["url"] + HALAMAN_PROPERTI)
    _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, "[data-modal-open='modal-tambah-properti']")))
    return driver


def _buka_modal_tambah(driver):
    """Buka modal Tambah Data Properti dari tombol di topbar."""
    tombol = driver.find_element(
        By.CSS_SELECTOR, "[data-modal-open='modal-tambah-properti']")
    _klik(driver, tombol)
    _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, "#modal-tambah-properti.is-open")))


def _isi_form_tambah(driver, **nilai):
    """Isi formulir modal tambah. `lokasi` dipilih lewat Select."""
    bawaan = {"luas_m2": "120", "luas_bangunan": "90", "jumlah_kamar": "3",
              "jumlah_kamar_mandi": "2", "harga": "900000000",
              "lokasi": "Bekasi"}
    bawaan.update(nilai)
    id_map = {"luas_m2": "tambah-luas-m2", "luas_bangunan": "tambah-luas-bangunan",
              "jumlah_kamar": "tambah-kamar", "jumlah_kamar_mandi": "tambah-kamar-mandi",
              "harga": "tambah-harga", "lokasi": "tambah-lokasi"}
    for kunci, isi in bawaan.items():
        elemen = driver.find_element(By.ID, id_map[kunci])
        if elemen.tag_name == "select":
            Select(elemen).select_by_visible_text(isi)
        else:
            elemen.clear()
            elemen.send_keys(isi)


def _kirim_modal(driver, pemilih="#modal-tambah-properti"):
    modal = driver.find_element(By.CSS_SELECTOR, pemilih)
    _klik(driver, modal.find_element(By.CSS_SELECTOR, "button[type='submit']"))
    # Redirect + render daftar tidak sinkron dengan DOM; tunggu modal tertutup
    # dan halaman daftar tampil agar penguncian berikutnya tidak prematur.
    _tunggu(driver, EC.invisibility_of_element_located(
        (By.CSS_SELECTOR, pemilih)))
    time.sleep(0.3)


def _jumlah_baris(driver):
    return len(driver.find_elements(
        By.CSS_SELECTOR, ".data-table tbody tr"))


def _tunggu_jumlah_baris(driver, jumlah, detik=15):
    """Tunggu tabel menampilkan jumlah baris persis `jumlah`."""
    _tunggu(driver, lambda d: _jumlah_baris(d) == jumlah, detik)
    return _jumlah_baris(driver)


def _cari_baris(driver, teks):
    """Kembalikan baris tabel yang memuat `teks`, atau None bila tidak ada."""
    for baris in driver.find_elements(By.CSS_SELECTOR, ".data-table tbody tr"):
        if teks in baris.text:
            return baris
    return None


def _banner_danger(driver, detik=15):
    return _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".alert--danger")), detik)


# --------------------------------------------------------------------- guard

def test_admin_tanpa_sesi_dialihkan_ke_login(driver, server):
    driver.get(server["url"] + "/admin")
    _tunggu(driver, EC.presence_of_element_located((By.ID, "password")))
    assert "/admin/login" in driver.current_url


def test_login_salah_menampilkan_pesan(driver, server):
    driver.get(server["url"] + "/admin/login")
    driver.find_element(By.ID, "password").send_keys("sandi-yang-salah")
    _klik(driver, driver.find_element(
        By.CSS_SELECTOR, "button[type='submit']"))
    banner = _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".alert--danger")))
    assert "salah" in banner.text.lower()
    assert "/admin/login" in driver.current_url


def test_login_benar_masuk_dashboard(driver, server):
    masuk_admin(driver, server)
    _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".topbar-title")))
    assert driver.current_url.rstrip("/").endswith("/admin")
    assert "Ringkasan operasional" in driver.find_element(
        By.CSS_SELECTOR, ".topbar-title").text


# ------------------------------------------------------------------ tambah data

def test_tambah_data_latih_muncul_di_tabel(driver, server):
    """Data yang diisi lewat modal harus langsung terlihat di tabel terbaru."""
    masuk_admin(driver, server)
    _buka_properti(driver, server)
    sebelum = _jumlah_baris(driver)

    _buka_modal_tambah(driver)
    _isi_form_tambah(driver, luas_m2="135", harga="1250000000", jumlah_kamar="4")
    _kirim_modal(driver)

    # Redirect ke daftar properti; baris baru tampil paling atas (urut id DESC).
    _tunggu_jumlah_baris(driver, sebelum + 1)
    assert _jumlah_baris(driver) == sebelum + 1

    baris_baru = _cari_baris(driver, "1.250.000.000")
    assert baris_baru is not None, "baris baru tidak tampil di tabel"
    assert "135" in baris_baru.text


def test_kategori_dihitung_dari_median_kota(driver, server):
    """Baris baru selalu mendapat kategori Murah atau Mahal, tidak kosong.

    DB E2E dimulai kosong, jadi test menambah dua baris sendiri: baris pertama
    (1,5 miliar) menjadi acuan median, baris kedua (di bawah median) dihitung
    otomatis sebagai Murah. Baris dicari berdasarkan harganya, bukan posisi.
    """
    masuk_admin(driver, server)
    _buka_properti(driver, server)
    _buka_modal_tambah(driver)
    _isi_form_tambah(driver, luas_m2="150", harga="1500000000")
    _kirim_modal(driver)
    _tunggu(driver, lambda d: _cari_baris(d, "1.500.000.000") is not None)

    _buka_modal_tambah(driver)
    _isi_form_tambah(driver, luas_m2="100", harga="750000000")
    _kirim_modal(driver)
    _tunggu(driver, lambda d: _cari_baris(d, "750.000.000") is not None)

    baris_kedua = _cari_baris(driver, "750.000.000")
    assert baris_kedua is not None, "baris kedua tidak tampil di tabel"
    assert "Murah" in baris_kedua.text, (
        f"kategori tidak dihitung pada baris: {baris_kedua.text!r}")


# ------------------------------------------ penolakan input (mengunci PR #25)

def test_input_tidak_sah_menampilkan_banner_bukan_json(driver, server):
    """Admin yang salah ketik harus melihat halaman panel dengan banner merah.

    Sebelum diperbaiki, server membalas JSON mentah dan seluruh isian hilang.
    """
    masuk_admin(driver, server)
    _buka_properti(driver, server)
    sebelum = _jumlah_baris(driver)

    _buka_modal_tambah(driver)
    # Browser menormalkan "1.600" menjadi "1.6" pada <input type="number">.
    _isi_form_tambah(driver, luas_m2="1.6", harga="900000000")
    _kirim_modal(driver)

    banner = _banner_danger(driver)
    assert "luas_m2 minimal 10" in banner.text
    # Halaman tetap halaman panel, bukan respons JSON.
    assert driver.find_element(By.CSS_SELECTOR, ".topbar-title").is_displayed()
    assert "/admin/properti" in driver.current_url
    assert _jumlah_baris(driver) == sebelum, "baris tidak sah tetap tersimpan"


def test_penolakan_menjaga_halaman_panel_tetap_tampil(driver, server):
    """Setelah input ditolak, admin tetap di halaman panel dengan banner merah.

    UI saat ini tidak lagi mengembalikan isian lewat render ulang (banner JSON
    hilang), melainkan redirect ke daftar properti dengan flash `.alert--danger`.
    Isian di modal selalu dimulai kosong; yang dikunci di sini adalah halaman
    panel tetap tampil dan banner menjelaskan alasan penolakan.
    """
    masuk_admin(driver, server)
    _buka_properti(driver, server)
    _buka_modal_tambah(driver)
    _isi_form_tambah(driver, luas_m2="1.6", harga="975000000", jumlah_kamar="4")
    _kirim_modal(driver)
    banner = _banner_danger(driver)

    # Halaman daftar masih tampil, bukan respons JSON mentah.
    assert "/admin/properti" in driver.current_url
    assert driver.find_element(By.CSS_SELECTOR, ".topbar-title").is_displayed()
    assert "luas_m2 minimal 10" in banner.text
    # Modal tambah tetap dapat dibuka untuk perbaikan data.
    _buka_modal_tambah(driver)
    assert driver.find_element(By.ID, "tambah-luas-m2").is_displayed()


def test_input_bukan_angka_ditolak_dengan_banner(driver, server):
    """`<input type="number">` menolak huruf di sisi browser; server tetap menjaga.

    Nilai dikirim lewat JS untuk melewati validasi bawaan browser, menirukan
    pemanggil yang mengirim body mentah.
    """
    masuk_admin(driver, server)
    _buka_properti(driver, server)
    _buka_modal_tambah(driver)
    # Pilih lokasi dulu karena validasi memeriksa lokasi sebelum angka.
    _isi_form_tambah(driver, lokasi="Bekasi")

    driver.execute_script("""
        const f = document.querySelector('#modal-tambah-properti form');
        f.querySelector('#tambah-luas-m2').value = 'abc';
        f.submit();
    """)
    banner = _banner_danger(driver)
    # Validasi memeriksa `luas_m2` sebagai angka: "abc" lewat JS dikirim apa adanya,
    # pesan bisa berupa "wajib diisi" atau "harus berupa angka yang valid".
    assert "luas_m2" in banner.text or "Luas tanah" in banner.text


# -------------------------------------------------------------------- hapus

def test_hapus_baris_lewat_modal_konfirmasi(driver, server):
    """Tombol Hapus membuka modal konfirmasi; test menyetujuinya."""
    masuk_admin(driver, server)
    _buka_properti(driver, server)

    _buka_modal_tambah(driver)
    _isi_form_tambah(driver, luas_m2="777", harga="800000000")
    _kirim_modal(driver)
    _tunggu(driver, lambda d: _cari_baris(d, "777") is not None)

    baris_777 = _cari_baris(driver, "777")
    assert baris_777 is not None, "baris uji 777 tidak tampil di tabel"
    tombol_hapus = baris_777.find_element(
        By.CSS_SELECTOR, "[data-delete-properti]")
    _klik(driver, tombol_hapus)
    _tunggu(driver, EC.presence_of_element_located(
        (By.CSS_SELECTOR, "#modal-hapus-properti.is-open")))
    _klik(driver, driver.find_element(
        By.CSS_SELECTOR, "#form-hapus-properti button[type='submit']"))
    _tunggu(driver, lambda d: _cari_baris(d, "777") is None)

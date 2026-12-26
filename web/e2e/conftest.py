"""Perkakas bersama untuk test E2E (Selenium).

Kenapa Selenium hanya dipakai di sini: aplikasi web Rumah Point bersifat
server-rendered (Flask + Jinja). Sebagian besar perilakunya sudah terbukti lewat
Flask test client di `web/test_auth_api.py`. Yang TIDAK bisa dibuktikan tanpa
browser hanyalah hal-hal berikut, dan itulah isi `web/e2e/`:

- halaman benar-benar tampil (bukan 500 yang kebetulan berisi HTML),
- angka hasil model sampai ke mata pembaca dan tidak basi,
- berkas gambar grafik benar-benar ter-*load*, bukan 404,
- navigasi antarhalaman bekerja lewat klik, bukan GET langsung.

Server dijalankan di port acak (127.0.0.1:0) dengan DB sementara hasil migrasi.
Penjaga `_pastikan_db_sementara` di bawah menolak berjalan bila DB menunjuk
`database/properti.db` sungguhan.
"""
import os
import socket
import sys
import threading
import time

import pytest
from werkzeug.serving import make_server

AKAR = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
if AKAR not in sys.path:
    sys.path.insert(0, AKAR)

DB_PRODUKSI = os.path.join(AKAR, "database", "properti.db")


def _pastikan_db_sementara(jalur):
    """Jaring pengaman: test tidak boleh menulis ke DB dataset yang di-commit."""
    nyata = os.path.realpath(jalur)
    if nyata == os.path.realpath(DB_PRODUKSI):
        raise RuntimeError(
            f"Test E2E menunjuk DB produksi ({nyata}). Batalkan: test akan "
            "menambah/menghapus baris data latih sungguhan.")


def _port_bebas():
    with socket.socket() as s:
        s.bind(("127.0.0.1", 0))
        return s.getsockname()[1]


@pytest.fixture(scope="session")
def server(tmp_path_factory):
    """Server Flask hidup di thread latar, DB sementara, port acak."""
    from database import auth
    from database.migrate import apply as apply_migrations

    direktori = tmp_path_factory.mktemp("e2e-db")
    jalur_db = str(direktori / "e2e.db")
    apply_migrations(jalur_db, verbose=False)

    os.environ["ADMIN_EMAIL"] = "admin@e2e.local"
    os.environ["ADMIN_USERNAME"] = "admin-e2e"
    os.environ["ADMIN_PASSWORD"] = "sandi-e2e-uji"
    os.environ["JWT_SECRET"] = "rahasia-e2e"

    import web.app as webapp
    webapp.DB = jalur_db
    _pastikan_db_sementara(webapp.DB)
    webapp.app.config.update(TESTING=False)

    con = auth.koneksi(jalur_db)
    auth.pastikan_admin(con)
    con.close()

    port = _port_bebas()
    srv = make_server("127.0.0.1", port, webapp.app, threaded=True)
    thread = threading.Thread(target=srv.serve_forever, daemon=True)
    thread.start()

    # Tunggu sampai benar-benar melayani, bukan sekadar thread hidup.
    for _ in range(50):
        try:
            with socket.create_connection(("127.0.0.1", port), timeout=0.5):
                break
        except OSError:
            time.sleep(0.1)

    yield {"url": f"http://127.0.0.1:{port}", "db": jalur_db, "webapp": webapp}

    srv.shutdown()
    thread.join(timeout=5)


@pytest.fixture(scope="session")
def driver(server):
    """Satu Chromium headless untuk seluruh sesi test.

    Dijadikan fixture ber-scope session supaya browser tidak dibuka-tutup 10 kali;
    itu yang membuat test E2E lambat dan rapuh.
    """
    from selenium import webdriver
    from selenium.webdriver.chrome.options import Options

    opsi = Options()
    opsi.add_argument("--headless=new")
    opsi.add_argument("--no-sandbox")
    opsi.add_argument("--disable-dev-shm-usage")
    opsi.add_argument("--disable-gpu")
    opsi.add_argument("--window-size=1280,900")
    # Tanpa ini, Chromium bisa menggantung menunggu koneksi keluar di lingkungan tertutup.
    opsi.add_argument("--disable-features=NetworkService")
    opsi.page_load_strategy = "eager"

    try:
        d = webdriver.Chrome(options=opsi)
    except Exception as galat:  # pragma: no cover - lingkungan tanpa browser
        pytest.skip(f"Chromium/ChromeDriver tidak tersedia: {galat}")

    d.set_page_load_timeout(30)
    yield d
    d.quit()


@pytest.fixture(autouse=True)
def _bersihkan_cookie(driver, server):
    """Tiap test mulai tanpa sesi, supaya urutan test tidak saling memengaruhi."""
    driver.delete_all_cookies()
    yield


def masuk_admin(driver, server):
    """Login panel admin lewat formulir sungguhan (bukan menyuntik cookie).

    Tunggu hingga halaman dashboard tampil sebelum kembali: tanpa penantian ini,
    request berikutnya bisa menyusul POST login yang belum selesai dan cookie
    sesi belum sempat tersimpan, sehingga halaman yang baru dimuat mengarahkan
    lagi ke login.
    """
    from selenium.webdriver.common.by import By
    from selenium.webdriver.support import expected_conditions as EC
    from selenium.webdriver.support.ui import WebDriverWait

    driver.get(f"{server['url']}/admin/login")
    driver.find_element("id", "password").send_keys("sandi-e2e-uji")
    driver.find_element("css selector", "button[type='submit']").click()
    WebDriverWait(driver, 15).until(EC.presence_of_element_located(
        (By.CSS_SELECTOR, ".topbar-title")))
    return driver

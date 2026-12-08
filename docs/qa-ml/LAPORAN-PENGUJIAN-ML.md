# Laporan Pengujian & Bug Report — Sisi ML Rumah Point

**Tanggal:** 8 Desember 2026
**Lingkup:** fitur Machine Learning (praproses, API prediksi, dan halaman yang menampilkan hasil model)
**Branch:** `feat/test-ml-e2e`
**Status akhir:** 184 test, 0 gagal

---

## 1. Ringkasan

Pengujian disusun mengikuti **piramida pengujian**: banyak test murah di dasar, sedikit
test mahal di puncak. Pembagiannya bukan pilihan gaya, melainkan mengikuti sifat
masing-masing komponen.

| Lapisan | Alat | Jumlah | Waktu | Yang dibuktikan |
|---|---|---:|---:|---|
| **E2E** | Selenium + Chromium headless | **21** | 11,3 s | Angka hasil model sampai ke pembaca; grafik benar-benar termuat |
| **Integrasi** | pytest + Flask test client | **71** | 13,5 s | Kontrak API `/predict`, `/auth/*`, `/history`, `/stats`, CRUD data latih |
| **Unit** | pytest | **92** | 3,9 s | Aturan praproses, parser angka, kanonik kota, usia, hash & sesi |
| **Total** | | **184** | ±29 s | |

**Kenapa Selenium hanya 21 dari 184 test.** Aplikasi web Rumah Point adalah Flask +
Jinja yang dirender di server. Tidak ada React, tidak ada `fetch`, tidak ada state di
browser — seluruh JavaScript-nya hanya 31 baris `site.js` (penanda daftar isi) dan satu
atribut `onsubmit="return confirm(...)"`. Untuk aplikasi seperti ini, Flask test client
sudah setara dengan browser dalam hal perilaku HTTP, dan jauh lebih cepat serta stabil.

Selenium dipakai **khusus** untuk empat hal yang tidak bisa dibuktikan lewat HTTP:

1. halaman benar-benar tampil (bukan 500 yang kebetulan berisi HTML),
2. **angka hasil model di halaman cocok dengan `dokumentasi.json`**,
3. berkas grafik SVG benar-benar ter-*load* (bukan 404),
4. navigasi bekerja lewat klik sungguhan.

Poin 2 adalah alasan utamanya. Repo ini pernah menyimpan angka lama (R² 0,85 dan akurasi
93,3 %) di antarmuka setelah model berubah menjadi R² 0,5142 dan akurasi 86,63 %.
Test E2E sekarang membandingkan **halaman dengan JSON**, bukan dengan angka yang ditulis
ulang di dalam test — jadi kejadian itu akan langsung tertangkap.

---

## 2. Komposisi test

### 2.1 Unit — 92 test

| Berkas | Jumlah | Cakupan |
|---|---:|---|
| `ml/test_train.py` | 26 | `_first_number`, `city_tier` (batas 25 & 100), `_kanonik`, `load_and_clean` (buang ekor, imputasi median, kategori per kota, `log10`) |
| `database/test_seed.py` | 32 | `first_number`, `to_int`, `kanonik`, `normalisasi_usia`, **paritas dengan `ml/train.py`** |
| `database/test_auth.py` | 34 | Skema migrasi, hash sandi, JWT, rotasi refresh, reuse-detection, rate-limit, bootstrap admin |

### 2.2 Integrasi — 71 test

| Berkas | Jumlah | Cakupan |
|---|---:|---|
| `web/test_auth_api.py` | 45 | Register, login, refresh, logout, ganti sandi, kelola sesi perangkat, isolasi riwayat antar-pengguna, guard admin, statistik, rate-limit, header keamanan, serta **validasi input data latih** (11 test) |
| `cloud_ml/test_predict.py` | 26 | `/health`, `/predict`: validasi masukan, imputasi median, normalisasi nama lokasi, aturan `cukup_data`, bentuk keluaran, format `_rupiah` |

### 2.3 E2E — 21 test

| Berkas | Jumlah | Cakupan |
|---|---:|---|
| `web/e2e/test_publik.py` | 12 | Landing, `/dokumentasi`, `/dokumentasi/perbandingan`, grafik, daftar isi, navigasi |
| `web/e2e/test_admin.py` | 9 | Guard rute, login, tambah/hapus data latih, penolakan input tidak sah |

---

## 3. Cara menjalankan

```bash
# Seluruh test kecuali E2E (cepat, tanpa browser) — ini yang jalan di CI harian
python -m pytest

# Hanya E2E (butuh Chromium/ChromeDriver)
python -m pytest -m e2e

# Satu berkas
python -m pytest cloud_ml/test_predict.py -q
```

Konfigurasi ada di `pytest.ini`. Marker `e2e` sengaja **dikecualikan** dari run default
(`addopts = -m "not e2e"`) supaya `python -m pytest` tetap bisa dijalankan di mesin tanpa
browser.

Di CI, test dibagi menjadi tiga job berdasarkan **dependensi**, bukan folder:

| Job | Dependensi | Yang dijalankan |
|---|---|---|
| `backend` | flask, flask-cors | `database/test_auth.py`, `web/test_auth_api.py` |
| `ml` | numpy, pandas, scikit-learn, joblib, flask | `ml/test_train.py`, `database/test_seed.py`, `cloud_ml/test_predict.py` |
| `e2e` | flask, flask-cors, selenium | `pytest web/e2e -m e2e` |

`database/test_seed.py` berada di job `ml` karena test paritasnya mengimpor `ml/train.py`
(butuh scikit-learn), dan `cloud_ml/test_predict.py` ikut di sana karena `/predict` adalah
aplikasi Flask. Job `e2e` memakai path eksplisit — tanpa itu pytest tetap **mengoleksi**
modul `ml/` dan `cloud_ml/`, lalu gagal saat impor.

### Pengaman DB

`web/e2e/conftest.py` menolak berjalan bila `webapp.DB` menunjuk
`database/properti.db`:

```python
def _pastikan_db_sementara(jalur):
    if os.path.realpath(jalur) == os.path.realpath(DB_PRODUKSI):
        raise RuntimeError("Test E2E menunjuk DB produksi ...")
```

Alasannya konkret: saat mengembangkan perbaikan validasi, satu request uji sempat menulis
baris nyasar ke `database/properti.db` (id 64484). Baris itu sudah dihapus dan berkas
dipulihkan, tetapi pengaman ini memastikan hal serupa tidak bisa terulang.

### Berkas laporan

| Berkas | Isi |
|---|---|
| `docs/qa-ml/LAPORAN-PENGUJIAN-ML.md` | Dokumen ini (Markdown) |
| `docs/qa-ml/Laporan-Pengujian-ML.xlsx` | Versi Excel: Petunjuk, Info Proyek, Piramida, 184 Test Case, Bug Report, Ringkasan |
| `docs/qa-ml/Laporan-Pengujian-ML.docx` | Versi Word untuk lampiran laporan |
| `docs/qa-ml/buat_laporan.py` | Generator Excel & Word |

Excel dan Word **tidak ditulis tangan**. `buat_laporan.py` menjalankan pytest sendiri lalu
membaca hasilnya dari XML, dengan prinsip yang sama seperti `ml/laporan.py`: angka dihitung,
bukan diketik. Menambah atau menghapus test cukup diikuti satu perintah:

```bash
python docs/qa-ml/buat_laporan.py
```

---

## 4. Bug report

### BUG-01 — Input bukan angka menyebabkan HTTP 500

| | |
|---|---|
| **Komponen** | `web/app.py` — `POST /properti` |
| **Severity** | Tinggi |
| **Status** | **Perbaikan** (commit `eeec470`, PR #25) |
| **Ditemukan oleh** | Pengujian manual + test otomatis |

**Deskripsi.** Panel admin memanggil `float(data["luas_m2"])` langsung. Nilai `"abc"`
melempar `ValueError` yang tidak tertangkap, sehingga Flask membalas **500 Internal Server
Error** alih-alih 400 Bad Request.

**Reproduksi.**
```bash
curl -X POST /properti -d 'luas_m2=abc&harga=900000000&...'
```

**Hasil sebelum:** `HTTP 500`
**Hasil sesudah:** `HTTP 400` + pesan `luas_m2 harus angka`

---

### BUG-02 — Nilai `"1.600"` tersimpan diam-diam sebagai 1,6 m²

| | |
|---|---|
| **Komponen** | `web/app.py` — `POST /properti` |
| **Severity** | Tinggi (data hilang tanpa jejak) |
| **Status** | **Perbaikan** (commit `eeec470`, PR #25) |
| **Temuan terkait** | PR #24 memperbaiki parser, tetapi **tidak menyentuh jalur ini** |

**Deskripsi.** Admin mengetik `1.600` pada kolom luas tanah, bermaksud 1.600 m². Browser
menormalkannya menjadi `1.6` pada `<input type="number">`, lalu server menyimpannya apa
adanya. Baris itu **diterima tanpa peringatan**, tetapi karena `luas_m2 < MIN_LUAS_TANAH`
(10), baris tersebut **dibuang saat pelatihan berikutnya**. Data masuk, data hilang, tanpa
satu pun pesan.

**Catatan penting.** Memperbaiki parser angka (`first_number` / `_first_number`) **tidak**
menyelesaikan ini, karena yang diterima server sudah berupa string `"1.6"` — niat asli
pengguna tidak bisa dipulihkan. Yang benar-benar menutup celah adalah **pemeriksaan
rentang di server**.

**Hasil sebelum:** `HTTP 302`, tersimpan `luas_m2 = 1.6`
**Hasil sesudah:** `HTTP 400` + `luas_m2 minimal 10 m2 (batas yang sama dengan data latih)`

---

### BUG-03 — Penolakan tampil sebagai JSON mentah, isian formulir hilang

| | |
|---|---|
| **Komponen** | `web/app.py` — `create()`, `web/templates/admin.html` |
| **Severity** | Sedang (usability) |
| **Status** | **Perbaikan** (commit `94a42bc`, PR #25) |
| **Ditemukan oleh** | Uji coba setelah BUG-01/BUG-02 diperbaiki |

**Deskripsi.** Setelah validasi ditambahkan, penolakan dibalas sebagai JSON:

```
status : 400
ctype  : application/json
body   : {"error":"luas_m2 minimal 10 m2 (batas yang sama dengan data latih)"}
```

Admin yang mengisi formulir melihat **halaman putih berisi JSON**, dan karena
`admin.html` belum punya satu pun atribut `value`, **ketujuh kolom yang sudah diisi ikut
hilang**. Untuk pemanggil API bentuk ini benar; untuk manusia yang sedang mengisi
formulir, ini merusak.

**Perbaikan.** `create()` membedakan pemakainya:

| Pemakai | Penolakan |
|---|---|
| Formulir panel (`request.form`) | Kembali ke `/admin` + banner `callout--danger`, isian dipertahankan, status 400 |
| API (`application/json`) | Tetap JSON, kontrak tidak berubah |

**Hasil sesudah:** banner merah "Data belum tersimpan.", `value="1.6"` dan opsi kota yang
dipilih tetap ada.

---

### BUG-04 — `POST /predict` tidak bisa diuji sama sekali

| | |
|---|---|
| **Komponen** | `cloud_ml/app.py` |
| **Severity** | Tinggi (satu-satunya endpoint produksi tanpa jaring pengaman) |
| **Status** | **Perbaikan** (commit di branch ini) |

**Deskripsi.** `cloud_ml/app.py` memuat model di tingkat modul:

```python
MODEL_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "model")
reg_model = joblib.load(os.path.join(MODEL_DIR, "price_regression.joblib"))
```

Berkas `*.joblib` berukuran ±1,5 GB dan **tidak pernah di-commit**. Akibatnya di mesin
bersih maupun di CI:

```
FileNotFoundError: .../cloud_ml/model/price_regression.joblib
```

Modul tidak bisa diimpor, sehingga `/predict` **nol test** — satu-satunya endpoint
produksi tanpa pengujian.

**Perbaikan.** Satu baris, tanpa mengubah perilaku runtime:

```python
MODEL_DIR = (os.getenv("RP_MODEL_DIR")
             or os.path.join(os.path.dirname(os.path.abspath(__file__)), "model"))
```

Test membangun model mini di direktori sementara lalu mengarahkan app lewat `RP_MODEL_DIR`.

**Batas yang disengaja.** Model mini menguji **kontrak API** (validasi, imputasi, aturan
`cukup_data`, bentuk keluaran), **bukan akurasi**. Akurasi hanya bisa diukur pada model
asli dengan data uji asli, dan itu milik `ml/test_train.py` + `ml/metrics.json`. Batas ini
ditulis di docstring berkas supaya tidak menyesatkan pembaca laporan.

---

### BUG-05 — Pemisah ribuan terbaca sebagai desimal

| | |
|---|---|
| **Komponen** | `ml/train.py` (`_first_number`), `database/seed.py` (`first_number`) |
| **Severity** | Sedang (laten — tidak mengubah data sekarang) |
| **Status** | **Perbaikan** (commit `ad17d16`, PR #24) |

**Deskripsi.** Parser hanya mengambil potongan angka pertama, sehingga:

| Input | Sebelum | Sesudah |
|---|---:|---:|
| `"5.750.000.000"` | 5,75 | 5.750.000.000 |
| `"1.600.000,5"` | 1,6 | 1.600.000,5 |

**Dampak pada data sekarang: nol.** Diperiksa 772.256 nilai dari seluruh CSV sumber —
tidak ada satu pun yang berubah. Perbaikan ini bersifat pencegahan untuk entri baru lewat
panel admin.

**Keputusan yang dipertahankan.** `"1.600"` sendirian tetap dibaca 1,6 karena ambigu
(1600 atau 1,6?). Ambang regex sengaja `{2,}` (minimal dua kelompok ribuan). Keputusan ini
dikunci di test: `test_first_number_satu_kelompok_ribuan_tetap_ambigu`.

---

### BUG-06 — Dua salinan aturan tanpa test paritas

| | |
|---|---|
| **Komponen** | `database/seed.py` ↔ `ml/train.py` |
| **Severity** | Sedang (risiko regresi diam-diam) |
| **Status** | **Perbaikan** (branch ini, `database/test_seed.py`) |

**Deskripsi.** `first_number`/`_first_number`, `MIN_LUAS_TANAH`, dan `MAKS_HARGA_PER_M2`
ada sebagai **dua salinan terpisah**. Kalau salah satu diubah tanpa yang lain, tidak ada
yang menangkapnya — akibatnya baris masuk DB dengan satu tafsiran lalu dibuang saat latih
dengan tafsiran lain.

**Perbaikan.** `database/test_seed.py` memuat dua test paritas:

```python
def test_first_number_seed_dan_train_sepakat():
    """Dua salinan aturan parser harus memberi hasil identik."""

def test_batas_kewarasan_seed_dan_train_sepakat():
    assert seed.MIN_LUAS_TANAH == train.MIN_LUAS_TANAH == 10
    assert seed.MAKS_HARGA_PER_M2 == train.MAKS_HARGA_PER_M2 == 1e8
```

---

## 5. Ringkasan bug

| ID | Komponen | Severity | Status | Commit |
|---|---|---|---|---|
| BUG-01 | `web/app.py` | Tinggi | Perbaikan | `eeec470` |
| BUG-02 | `web/app.py` | Tinggi | Perbaikan | `eeec470` |
| BUG-03 | `web/app.py` + template | Sedang | Perbaikan | `94a42bc` |
| BUG-04 | `cloud_ml/app.py` | Tinggi | Perbaikan | branch ini |
| BUG-05 | `ml/train.py` + `seed.py` | Sedang | Perbaikan | `ad17d16` |
| BUG-06 | `seed.py` ↔ `train.py` | Sedang | Perbaikan | branch ini |

Tidak ada bug berstatus terbuka.

---

## 6. Catatan dari proses pengujian

Empat hal ini ditemukan saat **menulis** test, bukan pada kode aplikasi. Dicatat karena
semuanya menuntut perubahan rancangan test, bukan sekadar perbaikan baris.

**a. Grafik memakai `loading="lazy"`.**
Pemeriksaan `img.naturalWidth` gagal untuk semua grafik karena browser belum memintanya.
Test harus menggulir elemen ke viewport lebih dulu. Ini justru memperkuat test: yang
dibuktikan benar-benar "gambar tampil saat dibaca pengguna", bukan "gambar ada di DOM".

**b. Angka penting disembunyikan di `<details>` terlipat.**
R² (0,5142) berada di dalam `<details>` yang tertutup. `element.text` di Selenium hanya
mengembalikan teks yang **terlihat**, jadi test harus membuka `<details>` dulu. Ini
membuat test lebih jujur: yang diuji adalah angka yang benar-benar terbaca pembaca.

**c. `persen` mengalikan 100, `desimal` tidak.**
Dua filter berbeda di `web/app.py`. Test pertama saya menyamakan keduanya sehingga gagal
palsu. Sekarang helper test meniru keduanya secara terpisah.

**d. Header `position: sticky` menghalangi klik.**
`.site-header` memakai `z-index: 30` dan menutupi tombol submit setelah halaman digulir,
menghasilkan `ElementClickInterceptedException`. Test sekarang menggulir elemen ke tengah
viewport sebelum mengklik — meniru perilaku pengguna sungguhan.

---

## 7. Yang belum dicakup

Ditulis apa adanya supaya tidak menimbulkan kesan cakupan lebih luas daripada kenyataan.

| Celah | Alasan | Rencana |
|---|---|---|
| **Akurasi model di CI** | Butuh joblib ±1,5 GB + data latih penuh; melatih di CI terlalu mahal | Diukur lokal, dikunci di `ml/metrics.json`; halaman web diuji terhadap JSON itu |
| **Form prediksi mobile lewat Selenium** | Butuh `flutter build web` (~5 menit) dan server ML hidup; rapuh | Sudah tertutup 61 `flutter test` (widget) |
| **Konsistensi data train↔cloud end-to-end** | `/predict` asli tidak bisa dijalankan tanpa joblib | Bisa ditutup dengan menambah joblib ke artefak CI (belum diputuskan) |
| **`/predict` dengan model asli** | Model mini hanya menguji kontrak, bukan angka prediksi | Lihat baris di atas |
| **Uji beban `/predict`** | Di luar lingkup piramida fungsional | Backlog QA: latency ≤ 3 detik |

---

## 8. Kesimpulan

1. Piramida pengujian kini punya **tiga lapisan yang terisi**, bukan hanya dasar.
2. **Enam bug ditemukan dan diperbaiki**, dua di antaranya berpotensi menghilangkan data
   latih tanpa jejak (BUG-02) dan satu membuat satu-satunya endpoint produksi tidak pernah
   diuji (BUG-04).
3. Angka hasil model di antarmuka sekarang **terkunci terhadap `dokumentasi.json`**,
   menutup risiko angka basi yang pernah terjadi di repo ini.
4. Pembagian alat mengikuti sifat komponen: **pytest untuk komputasi ML, Selenium untuk
   tampilan hasil ML**. Bukan preferensi, melainkan konsekuensi dari arsitektur
   server-rendered.

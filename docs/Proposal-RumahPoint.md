# RUMAH POINT: APLIKASI MOBILE PREDIKSI DAN KLASIFIKASI HARGA RUMAH DI INDONESIA BERBASIS FLUTTER DENGAN INTEGRASI CLOUD MACHINE LEARNING
**Proposal Produk PBL — Rumah Point**
**Format**: Format-Proposal-PBL-TI-Sem5 · Program Studi Teknik Informatika · Semester 5
**Tema**: Aplikasi mobile dengan minimal satu fitur berbasis Machine Learning, teruji mutunya
**Catatan**: Teks `[ISI: ...]` diisi tim (nama, NIM, dosen, mitra).

> **Arsitektur**: aplikasi **mobile (Flutter)** untuk memprediksi harga properti Indonesia (regresi) + kategori harga (klasifikasi). **Jalur prediksi**: mobile memanggil **cloud ML** langsung. **Jalur akun & data**: **login/register (JWT hybrid)**, **riwayat per-user**, serta **CRUD dataset + statistik (admin)** — semua yang menyentuh **database** ditangani **backend web** (Flask + SQLite), karena keterbatasan mobile mengakses DB langsung (sesuai arahan dosen).
>
> **Peran**: **User** (login, prediksi, riwayat) dan **Admin** (login role admin, kelola data + statistik). **Login wajib untuk seluruh fitur.** Keputusan cloud-ML (bukan on-device TFLite) dan adanya login **sudah diverifikasi dosen**.

---

## 1. Sampul dan Identitas Tim

### 1.1 Judul Produk
**RUMAH POINT: APLIKASI MOBILE PREDIKSI DAN KLASIFIKASI HARGA RUMAH DI INDONESIA BERBASIS FLUTTER DENGAN INTEGRASI CLOUD MACHINE LEARNING**
*Rumah Point* adalah aplikasi mobile (Flutter) yang membantu calon pembeli/penjual, mahasiswa, dan pelaku UMKM properti memperkirakan harga rumah dari atributnya (luas, kamar, usia, lokasi) di banyak kota Indonesia. Pengguna **login/register** untuk menyimpan dan menelusuri **riwayat** prediksinya. Perhitungan dilakukan **langsung oleh layanan cloud** (machine learning); sedangkan **akun, riwayat, dan pengelolaan data latih** dikelola lewat **backend web**, dengan **panel admin** untuk menambah/mengubah data dan melihat statistik.

### 1.2 Identitas Tim
Tim **4 mahasiswa**; **setiap anggota wajib coding & commit ke GitHub**.

| No | Nama | NIM | Peran & Ruang Lingkup Coding |
|----|------|-----|------------------------------|
| 1 | [ISI] | [ISI] | **Ketua Tim & Mobile Developer (Flutter/Dart)** — layar **Login/Register**, form prediksi, hasil, riwayat (sync server + cache lokal), `go_router`, `Riverpod`, `dio` + interceptor auto-refresh, `flutter_secure_storage`, build apk |
| 2 | [ISI] | [ISI] | **ML Engineer & Cloud Engineer (Python)** — dataset multi-kota + preprocessing, **encoding kota**, training regresi+klasifikasi, ekspor model, Flask `/predict` |
| 3 | [ISI] | [ISI] | **QA Engineer (Flutter/Python)** — test case (termasuk auth & riwayat), bug log, laporan QA, uji API |
| 4 | [ISI] | [ISI] | **Backend Web Engineer + Dokumentator (Python)** — **auth JWT hybrid**, **riwayat per-user**, **CRUD dataset + statistik admin** (Flask + SQLite), seed/union data, logbook, laporan |

### 1.3 Mata Kuliah Terintegrasi dan Dosen Pengampu
| Mata Kuliah | Kategori | Dosen Pengampu | Kelas |
|-------------|----------|----------------|-------|
| Pemrograman Mobile | 🔵 Inti | [ISI] | [ISI] |
| Pembelajaran Mesin | 🔵 Inti | [ISI] | [ISI] |
| Penjaminan Mutu Perangkat Lunak | 🟡 Pendukung | [ISI] | [ISI] |

Tahun Akademik: 2025/2026 · Koordinator PBL: Dian Hanifudin Subhi, S.Kom., M.Kom.

---

## 2. Ringkasan Eksekutif
Harga properti Indonesia sangat bervariasi dan sulit diperkirakan awam, sehingga penawaran bisa tidak wajar. **Rumah Point** memungkinkan **pengguna terautentikasi** memasukkan atribut rumah (luas, kamar, usia, lokasi) pada aplikasi mobile; data **diproses langsung oleh layanan cloud** (Flask) yang menjalankan model machine learning untuk menghasilkan **estimasi harga** (regresi), **kategori** Murah/Mahal (klasifikasi), dan **rekomendasi singkat**. Melalui **login/register (JWT hybrid)**, setiap pengguna **menyimpan dan menelusuri riwayat** prediksinya (server-side + cache offline). **Admin** mengelola data properti (CRUD) dan melihat **statistik** melalui web. Semua operasi yang menyentuh **database** dilakukan lewat **backend web** (Flask + SQLite); prediksi (tanpa DB) diakses langsung oleh mobile. Dataset dibangun **lintas banyak kota** (union sumber per-kota, diperluas bertahap) dengan model baseline **R² regresi 0,85** dan **akurasi klasifikasi 93,3%** (7 kota).

---

## 3. Latar Belakang dan Rumusan Masalah

### 3.1 Latar Belakang
Pasar properti Indonesia memiliki rentang harga sangat lebar dan berbeda tiap daerah. Calon pembeli/penjual, mahasiswa, serta UMKM sulit menilai kewajaran harga tanpa data pembanding dan keahlian. [ISI: mitra bila ada]. Dengan **riwayat per-pengguna**, aplikasi menjadi lebih berguna: pembeli dapat membandingkan beberapa kandidat properti dari waktu ke waktu.

### 3.2 Rumusan Masalah
"Bagaimana membantu pengguna memperkirakan harga rumah dari atributnya di banyak kota Indonesia lewat aplikasi mobile yang **menyimpan riwayat per-pengguna** (login), sekaligus menyediakan pengelolaan data & statistik bagi admin?"

### 3.3 Studi Kelayakan Teknis dan Data
- **Strategi dataset (multi-kota, bertahap)**:
  - **Rute B (baseline)**: **union** dataset properti per-kota yang tersedia — `uas-properti` (Jabodetabek), `FluffHound/east_surabaya` (Surabaya), `HaafizHhamda/ColectDataRumah` (Bekasi) — dipetakan ke skema seragam `properti` + kolom `sumber`. Baseline awal: 7 kota, 3.730 baris.
  - **Rute A (sudah dijalankan)**: FLUS Kaggle `zororaka/indonesia-affordable-housing` (CC0, 425 kab/kota) — hanya `subsidy_status=komersil` masuk latih (±39 rb baris); subsidi untuk JSON acuan (belum dibangun).
  - **Rute C (DISETUJUI tim+dosen Okt 2026, sudah dijalankan)**: scraping mandiri comply `robots.txt`, delay ≥4s, tanpa API/ajax — **99.co 214 kota (indeks habis)** & **rumah123** (sitemap SRP resmi; 211/331 kab/kota berjalan). Atribusi + catatan ToS di `dataset/README.md`.
  - **Keputusan dosen Okt 2026 (final)**: "masukkan seluruh kota yang ada di Indonesia dengan data apa adanya" — tanpa floor kota; kualitas **dibuka ke pengguna**, bukan disembunyikan dengan memangkas kota. ~~lewat tier 5 level~~ → **direvisi 21 Okt 2026** menjadi dua tingkat yang berdasar eksperimen kurva belajar: wilayah dengan **≥100 baris** data latih dianggap cukup, selain itu diberi peringatan satu kalimat ("Model belum punya cukup data untuk wilayah ini — estimasi bisa kurang akurat") yang tampil di form **dan** di respons `/predict` (`cukup_data` + `peringatan`). Garis 100 diambil dari kurva belajar, bukan dari angka 150 yang lama (angka 150 dipertahankan sebagai **target pengumpulan data**, bukan penanda akurasi). **Hasil akhir: 595 nama lokasi / 64.650 baris** di basis data — setara **403 kabupaten/kota** resmi setelah nama dipetakan; **118** di antaranya berdata ≥100 baris (cap 2000/kota; filter entri internasional + peta-ulang nama non-administratif ke induknya).
- **Skema seragam**: `provinsi, lokasi, luas_m2, luas_bangunan, jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, harga` (target regresi) + `sumber`; `provinsi` dimigrasikan dan di-backfill terlebih dahulu untuk baseline 7 kota. Mobile menggunakan pilihan bertingkat provinsi → kota/kabupaten. `kategori_harga` **diturunkan dari median harga per nama lokasi** (≥ median → Mahal).
- **Kelayakan ML**: RandomForest regresi & klasifikasi terlatih cepat di laptop tanpa GPU; di-deploy ke cloud & dipanggil langsung mobile.
- **Kelayakan akun/backend**: JWT + SQLite ringan, achievable 16 minggu.
- **Catatan teknis**: `harga` skew kanan → **log10**; luas kadang teks ("68.0 m2") → parsing; nama kota dinormalisasi; `luas_bangunan`/field kosong → **imputasi median** (tersimpan di artefak model).

---

## 4. Tujuan dan Ruang Lingkup Proyek

### 4.1 Tujuan Proyek
Menghasilkan aplikasi mobile **berautentikasi** yang memperkirakan harga properti Indonesia (regresi) dan kategori harga (klasifikasi) dari input atribut di banyak kota, dijalankan di cloud, **menyimpan riwayat per-user via backend**, teruji mutu, plus **panel admin** untuk kelola data & statistik.

### 4.2 Ruang Lingkup (Yang Dikerjakan dan Yang Tidak Dikerjakan)
**Dikerjakan:**
- Mobile (Flutter): **Login/Register**, form input → hasil → **riwayat per-user (server + cache offline)**. Prediksi memanggil cloud langsung.
- Layanan cloud (Flask): `/predict` (regresi + klasifikasi) — **tanpa DB**.
- **Backend web (Flask + SQLite)**: **auth JWT hybrid** (register/login/refresh/logout), **riwayat per-user**, **CRUD dataset + statistik (admin)**.
- **Database (SQLite)**: `users`, `refresh_tokens`, `history`, `properti` (dibaca `ml/train.py`).
- **Dataset multi-kota** (baseline union Rute B; perluasan melalui sumber berizin Rute A atau Rute C hanya setelah keputusan tim/dosen).
- Form wilayah bertingkat **provinsi → kota/kabupaten** ketika data dan model untuk wilayah tersebut telah lolos validasi.
- [ML-Regresi] Estimasi harga; [ML-Klasifikasi] kategori + confidence; rekomendasi rule-based.

**Tidak dikerjakan:**
- Web sebagai perantara **prediksi** (prediksi tetap mobile→cloud).
- Pembayaran/booking; integrasi listing real-time; estimasi KPR/pajak; appraisal resmi.
- Login sosial/OAuth/Firebase (auth memakai **JWT** mandiri).

### 4.3 Pemangku Kepentingan
| Peran / Pihak | Kepentingan |
|---------------|-------------|
| User (terautentikasi) | Prediksi harga + riwayat tersimpan |
| Admin | Kelola data properti + statistik |
| Dosen Pengampu | Memastikan ML terintegrasi & teruji |
| Tim Pengembang | Menyelesaikan sesuai kriteria |
| [ISI: Mitra] | Validasi kewajaran harga / penyedia data |

### 4.4 Asumsi dan Batasan
- **Asumsi**: data tiap kota cukup untuk pelatihan; akses internet saat demo (cloud + backend).
- **Batasan**: cakupan kota bergantung ketersediaan data (bertahap); akurasi antar-wilayah tidak seragam; **kunci JWT & rahasia via env var**, tidak di repo.

### 4.5 Kriteria Keberhasilan
Mengacu RPP §6.2 + fitur akun:
- Aplikasi mobile terpasang & berjalan (demo live).
- **Login/register berfungsi**; riwayat **tersimpan per-user** & tampil (online & cache offline).
- Fitur ML memberi output nyata (estimasi harga + kategori + confidence).
- Metrik jelas: **regresi** R²/RMSE/MAE (+ per-kota); **klasifikasi** akurasi/precision/recall + confusion matrix.
- **Admin** dapat CRUD data & statistik; endpoint admin **hanya untuk role admin**.
- Rencana uji dieksekusi ≥15–20 test case (termasuk **auth**: salah login, token kedaluwarsa, akses tanpa token/role salah ditolak, isolasi riwayat).
- Baseline tercapai (7 kota): **R² 0,85 (RF)**, **akurasi kategori 93,3%**. Pasca-ekspansi nasional "apa adanya" (Okt 2026): R² **0,4915**, akurasi **86,47%** — penurunan ini konsekuensi yang disetujui dosen; dibuka ke pengguna lewat peringatan cakupan data (`cukup_data`), metrik per-kota tetap tersedia di `ml/metrics.json`. Catatan 22 Okt: angka 0,85/93,3 % sempat tertinggal di FAQ, Disclaimer, dan landing page padahal model sudah lama berubah — kini ketiganya memakai angka terkini.

---

## 5. Deskripsi Produk yang Diusulkan

### 5.1 Gambaran Umum Solusi
Pengguna **login/register**. Pada beranda ia mengisi form atribut rumah dan memilih wilayah **provinsi → kota/kabupaten** (hanya kota yang didukung model yang tampil), menekan "Hitung"; **aplikasi mengirim data langsung ke cloud ML** (tanpa DB) untuk estimasi harga + kategori + rekomendasi. Hasil **otomatis tersimpan ke riwayat** (dikirim ke backend, ditautkan ke user). Layar Riwayat menampilkan prediksi milik user (server; ada **cache lokal** untuk offline). **Admin** memakai web untuk menambah/mengubah data properti & memantau statistik; perubahan data memicu **retrain** model.

### 5.2 Pengguna dan Skenario Penggunaan
- **User**: Login/Register → isi form → Hasil → Riwayat (otomatis tersimpan).
- **Admin**: Login (role admin) → panel CRUD data → lihat statistik.
- **Sistem**: access token kedaluwarsa → auto-refresh; refresh gagal → arahkan ke Login.

### 5.3 Daftar Fitur Utama
1. **[ML-Regresi]** Estimasi harga properti (cloud).
2. **[ML-Klasifikasi]** Kategori harga + confidence (cloud).
3. **Auth (JWT hybrid)**: register/login/refresh/logout; peran user & admin.
4. **Riwayat per-user** (server + cache offline).
5. Mobile Flutter: Login, Register, Form, Hasil, Riwayat.
6. **Backend web**: CRUD dataset + **statistik** (admin).
7. Rekomendasi singkat (rule-based).

---

## 6. Rancangan Teknis Awal

### 6.1 Rancangan Arsitektur (Prediksi langsung; Akun & Data via backend)
```
Mobile (Flutter) --POST /predict (tanpa DB/auth)--> Cloud ML (RF regresi+klas) --> hasil --> Mobile
Mobile --login/register/refresh/riwayat--> Backend Web (Flask + SQLite + JWT)
Admin(web) --CRUD dataset + statistik--> Backend Web --> SQLite --(train.py)--> model --> Cloud ML
```
- **Client (Flutter/Dart)**: layar **Login, Register, Form, Hasil, Riwayat**; `go_router`, `Riverpod`, `dio` + **interceptor** (sisip access token, auto-refresh saat 401), `flutter_secure_storage` (refresh token), `shared_preferences` (cache riwayat). Build `flutter build apk`.
- **Cloud ML (Flask, deploy VPS/cloud)**: `POST /predict` muat model `.joblib`; imputasi `luas_bangunan` via `meta.json`; **tanpa akses DB**; CORS untuk uji lintas-perangkat.
- **Backend Web (Flask + SQLite)** — satu-satunya pemegang DB: `POST /auth/*`, `GET/POST/DELETE /history` (per user, butuh access), CRUD `properti` + `GET /stats` (khusus role admin).
- **Database (SQLite)**: `users`, `refresh_tokens`, `history`, `properti`.

### 6.2 Metodologi Machine Learning & Cloud
- **Sumber latih**: DB `properti` — **union 595 nama lokasi / 64.650 baris** (= 403 kabupaten/kota
  resmi setelah nama dipetakan) (baseline awal 7 kota/3.730; ekspansi nasional Okt 2026 — lihat §3.3).
  `harga` → **log10**; `kategori_harga` = median harga per nama lokasi (≥ median → Mahal).
- **Fitur**: `luas_m2, luas_bangunan, jumlah_kamar, jumlah_kamar_mandi, usia_bangunan` + `lokasi` (OneHot, handle_unknown ignore). Kosong → **imputasi median** (median disimpan di artefak, dipakai juga cloud).
- **Split** 80/20; baseline Linear Regression vs utama **RandomForest**; **evaluasi per-region** (R²/MAE per kota). Pembanding algoritma non-linear lain (SVR, KNN, SVC, *boosting*) **belum pernah dijalankan** — rencananya di §6.4. Alasan memilih RF saat ini adalah **kelayakan komputasi** (satu pustaka untuk regresi & klasifikasi, latih cepat tanpa GPU) dan konsistensi literatur, **bukan** hasil perbandingan.
- **Hasil (aktual)**: baseline 7 kota RF **R²=0,85**, akurasi **93,3%**. Pasca-ekspansi nasional "apa adanya" (keputusan dosen; dibuka ke user lewat `cukup_data` + peringatan, bukan lewat memangkas kota): RF **R²=0,4915**, akurasi **86,47%**, metrik per-kota di `ml/metrics.json`. Galat khas ≈ **1,45×** (MAE log10 0,159). **MAE rupiah Rp 1,83 M bukan selisih khas** — diukur 22 Okt pada 12.930 baris uji, **dua pertiganya berasal dari 36 baris mustahil di set uji** (harga placeholder / Rp 11,1 triliun). Bentuk galat yang benar-benar dialami user: **setengah prediksi ≤1,18×, 3 dari 4 ≤1,48×, 9 dari 10 ≤2,06×, 4,45 % baris >3×**. Rincian + cara ukurnya: `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §11–§12.
- **Kewarasan baris (22 Okt)**: `ml/train.py` menyaring `harga/luas_m2 > Rp 100 juta/m²` atau `luas_m2 < 10` → **167 baris (0,26 %)** tidak ikut melatih; yang dilatih **64.483**. Efeknya pada penggaris, bukan pada model (MAE baris wajar Rp 595,5 jt → 578,5 jt; R² wajar 0,690 → 0,708). Verifikasi: tidak ada wilayah yang jatuh dari garis 100.
- **Deployment**: cloud Flask; akses via URL publik/tunnel.

### 6.3 Rancangan Auth (JWT hybrid)
- **Access token** JWT HS256, **TTL 15 menit**, klaim `user_id`, `role`, `exp`; header `Authorization: Bearer`.
- **Refresh token** opaque, **TTL 7 hari**, disimpan **ter-hash** di `refresh_tokens` + `family_id`.
- **Rotasi** tiap refresh; **deteksi reuse** → cabut satu family; **device-bound** (IP = sinyal lunak).
- Password di-hash (`werkzeug`/bcrypt); **secret JWT via env**; admin disable (`is_active=0`).

### 6.4 Dokumentasi Model di Web (rencana — arahan dosen 29 Okt 2026)

- **Tuntutan**: web wajib memuat dokumentasi **alasan pemilihan Random Forest + perbandingan dengan
  model lain**, serta **alur praproses sampai visualisasi** secara transparan. Pembanding dapat
  diambil dari jobsheet mata kuliah (`LinearRegression`, `SVR`, `KNeighborsClassifier`,
  `GaussianNB`, `SVC`).
- **Batas**: halaman dokumentasi bersifat **read-only**. Web **tidak** melatih maupun memproses data;
  pelatihan dan praproses tetap di luar proses web.
- **Rancangan**: `ml/perbandingan.py` (metrik pembanding dengan split yang sama, **tanpa** mengubah
  model produksi) → `ml/laporan.py` (tabel praproses, grafik SVG, provenance) → rute
  `/dokumentasi` yang hanya membaca berkas statis. Dependensi web tetap `flask` + `flask-cors`.
- **Status**: rencana; rincian teknis dan fakta VPS terverifikasi ada di
  `docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md`.

---

## 7. Rencana Pengujian Awal (QA Plan Awal)
Sesuai RPP §4.4:
- **Ruang lingkup**: auth (register/login/refresh/logout), riwayat per-user & isolasi, form→hasil→riwayat, `/predict` cloud, CRUD & statistik admin, cache offline, error (field kosong, cloud/backend tak terjangkau, token kedaluwarsa).
- **Jenis**:
  - Fungsional: alur akun & prediksi; endpoint auth/riwayat/admin.
  - Non-fungsional: **performa/latency** prediksi ≤ 3 dtk; **keamanan** (akses tanpa/role salah → ditolak).
- **Target**: ≥15–20 test case (≥8 auth/riwayat/admin); bug di bug log.
- **Jadwal**: draf Mg 9, interim Mg 12, final Mg 15.

---

## 8. Rencana Kerja dan Organisasi Tim

### 8.1 Jadwal dan Milestone (16 Minggu)
| Minggu | Aktivitas | Milestone |
|--------|-----------|-----------|
| 1–3 | Tim, bangun **dataset union (Rute B)**, studi kelayakan | — |
| 4 | Proposal + QA plan awal | **CP-1 Proposal** |
| 5–8 | Scaffold mobile + cloud + **backend auth/riwayat**; baseline model | **CP-2 Milestone 1** |
| 9–12 | Integrasi login↔riwayat↔prediksi + CRUD/statistik admin + uji interim | **CP-3 Milestone 2** |
| 13–15 | Perbaikan, ekspansi kota (A/C), evaluasi per-region, dokumentasi | — |
| 16 | Demo Day | **CP-4 Final** |

### 8.2 Pembagian Peran dan Tanggung Jawab (4 Anggota)
- **A1 Mobile** (`feat/mobile`): Login/Register/Form/Hasil/Riwayat, interceptor auto-refresh, `flutter_secure_storage`, cache riwayat.
- **A2 ML & Cloud** (`feat/ml-cloud`): union dataset, encoding kota, `train.py`, `cloud_ml/app.py`, ekspor model.
- **A3 QA** (`feat/qa`): `test_cases.md`, `bug_log.md`, uji API (auth/history/predict), uji Flutter.
- **A4 Backend & Docs** (`feat/backend-db`): `web/app.py` (JWT auth, history, admin CRUD, stats), skema DB, seed/union, `dataset/README.md`, logbook, laporan.

**Alur Git**: branch `feat/*` → PR → review → merge `main` (buildable). Repositori = deliverable CP-4 (RPP §9.2).

---

## 9. Rencana Mitra Industri (Opsional)
[ISI: mitra — agen properti/UMKM/PPAT untuk validasi kewajaran harga & pasokan data multi-kota]. Bila tidak ada: "Tidak ada mitra pada tahap proposal".

---

## 10. Lampiran
- **Sumber data union (581 lokasi)**: GitHub `d1041251013-lab/uas-properti`, `FluffHound/east_surabaya_house_predict`, `HaafizHhamda/ColectDataRumah`, scraping mandiri **99.co** (214 kota) & **rumah123** (Rute C, disetujui Okt 2026), FLUS Kaggle `zororaka/indonesia-affordable-housing` (CC0, komersil). Rincian + atribusi + jumlah baris per sumber: `dataset/README.md`.
- **Atribusi & lisensi** (RPP §10): sumber pihak ketiga (scraping listing publik) wajib diatribusi & **diperiksa lisensi/ToS**.
- **Metrik**: `ml/metrics.json` (64.650 baris / 595 nama lokasi: R² 0,4915; akurasi 86,47 %; per-kota di `regression_by_city`. Baseline 7 kota lama: R² 0,85; akurasi 93,3 % — angka lama ini sempat tertinggal di UI dan sudah dibetulkan). Catatan: `metrics.json` masih hasil training **20 Okt**, sebelum saring-ekor di `train.py` — isinya belum berubah sampai training berikutnya dijalankan, dan saat itu terjadi angka MAE/R² kepala ikut bergeser (lihat §6.2).
- **Cakupan data per wilayah**: `cloud_ml/model/cakupan_wilayah.json` (jumlah baris latih per kabupaten/kota, dibangun dari model lewat `python ml/build_wilayah.py`) dan `mobile/assets/data/wilayah.json` (bendera `didukung`, 515 entitas → 118 aman).
- **Referensi**: scikit-learn, Flask, `Flask-JWT-Extended`/`PyJWT`, `werkzeug`/bcrypt, `dio`, `go_router`, `Riverpod`, `shared_preferences`, `flutter_secure_storage`.

---

## 11. Status Implementasi
Fitur yang **sudah berjalan & teruji**: prediksi **mobile→cloud** (`/predict` regresi+klasifikasi + **peringatan cakupan data**: `cukup_data` + satu kalimat), **dataset union 595 nama lokasi / 64.650 baris** (= 403 kabupaten/kota resmi; 99.co 214 + rumah123 331 + FLUS komersil + sumber awal), **web CRUD dataset + statistik**, **CORS**, `AndroidManifest` (cleartext+INTERNET), `flutter analyze`/`test` lulus, tabel `cities`+provinsi (migrasi 005–006, `verify` lolos), pilihan wilayah **provinsi → kabupaten/kota** di mobile (515 entitas + pencarian + GPS) dengan bendera cakupan yang **dibangun dari model** (`python ml/build_wilayah.py`).
Fitur yang **sedang dikembangkan** (desain sudah final, lihat §4.2/§6): **Login/Register JWT hybrid**, **riwayat per-user server-side + cache offline**, **panel admin** (login role + statistik). Detail teknis (skema DB, kontrak API, spec auth) ada di `docs/RENCANA-EKSEKUSI.md`.
**Ekspansi data nasional: SUDAH DIEKSEKUSI (Okt 2026)** — keputusan dosen: "masukkan seluruh kota yang ada di Indonesia dengan data apa adanya"; Rute C (scraping 99.co & rumah123, comply robots/ToS didiskusikan) disetujui. Konsekuensi terdokumentasi: metrik global turun (R² 0,85→**0,4915**, akurasi 93,3%→**86,47%**) karena sebagian besar wilayah hanya punya sedikit baris — dibuka ke pengguna lewat peringatan cakupan data, bukan dengan memangkas kota. Cakupan: **403 dari 515** kabupaten/kota terpetakan ke data latih, **118** di antaranya berdata ≥100 baris (`cloud_ml/model/cakupan_wilayah.json`). Sisa: deduplikasi lintas portal, pembersihan nama lokasi di `seed.py` (**27 nama** = area setingkat provinsi → itu **Lorong 2**, sengaja tidak dipetakan dan **bukan bug**; **7 nama / 58 baris** yang benar-benar belum terpetakan; terpisah dari temuan **158 entitas ber- dua ejaan** yang justru paling merusak angka — lihat `dataset/README.md` §kebijakan dua lorong), keputusan untuk wilayah tanpa data (**112** entitas), endpoint `/cities` di server, JSON acuan subsidi FLUS.
**Revisi 21–22 Okt 2026**: jumlah level peringatan dan garis ambangnya dievaluasi ulang dengan eksperimen kurva belajar; tier 5 level (≥150/≥100/≥50/≥10/<10) digantikan dua tingkat berdasar bukti (n≥100 = cukup). Rinciannya: `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md`.

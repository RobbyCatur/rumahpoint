# RENCANA — DOKUMENTASI MODEL DI WEB

Status: **rencana, belum ada kode.** Disusun 29 Okt 2026 setelah arahan dosen.
Dokumen ini adalah catatan tunggal untuk pekerjaan itu supaya tidak hilang; semua angka di sini
**terukur pada 29 Okt 2026**, bukan perkiraan. Bila angka berubah, ubah di sini **dan** di
`ml/metrics.json` dalam langkah yang sama.

---

## 0. Ringkas tiga baris

1. Web wajib memuat **alasan pemilihan Random Forest + perbandingan dengan model lain**, serta
   **jejak praproses sampai visualisasi** secara transparan.
2. Web **tidak boleh** melatih atau memproses data; ia hanya **membaca artefak** yang dibuat di luar web.
3. Karena itu rancangannya tiga lapis: skrip offline → berkas statis (JSON + SVG) → rute web read-only.

---

## 1. Tuntutan dosen (29 Okt 2026)

- Di web harus ada **dokumentasi**, bukan hanya di laporan.
- Isinya minimal: **alasan memilih Random Forest**, dan **disarankan melakukan perbandingan dengan
  model lain**; model pembanding boleh diambil dari jobsheet kuliah
  (`D:\Kuliah\Semester 5\Project\Pembelajaran Mesin`).
- **Proses praproses sampai visualisasi** harus ditampilkan transparan.
- **Batasan:** training/praproses tetap di luar web. Ini bukan alasan untuk memindahkan pelatihan ke web.

Isi jobsheet yang relevan (hasil pemindaian `from sklearn…` di folder tersebut):

| Kebutuhan | Tersedia di jobsheet | Letak |
|---|---|---|
| Regresi | `LinearRegression`, `SVR` | Pertemuan 7, Pertemuan 11 |
| Klasifikasi | `KNeighborsClassifier`, `GaussianNB`, `SVC` | Pertemuan 9, Pertemuan 11 |
| Praktik baik | `StandardScaler`, `GridSearchCV`, `cross_val_score`, `classification_report` | tersebar |
| **Tidak ada** | `RandomForest`, `DecisionTree` | — |

Catatan: Random Forest **tidak** berasal dari jobsheet — ia pilihan proyek. Yang diambil dari jobsheet
adalah **pembandingnya**.

---

## 2. Fakta terverifikasi — VPS 29 Okt 2026

SSH: `ssh -p 46322 root@143.20.199.50` (hostname `robbycatur`). Endpoint ini **berbeda** dari yang
tertulis di `docs/DEPLOY-VPS.md` §0 (`108.181.4.225:25322`); dokumen itu sudah dikoreksi.

### 2.1 Perangkat

| | Nilai |
|---|---|
| OS / kernel | Ubuntu 24.04.4 LTS, `7.0.14-24-pve` (VM Proxmox) |
| CPU | **2 vCPU** |
| RAM | 4,0 Gi + swap 2,0 Gi. Menganggur (29 Okt): **781 MB terpakai, 3,3 Gi tersedia, swap penuh** karena model 1,5 GB ter-swap keluar; setelah restart cloud: 2,6 Gi terpakai, swap 175 MB |
| Disk | 49 G, bebas 36 G |
| Beban lain | PM2 juga menjalankan `bot` (241 MB), `spinwheel` (37 MB), `web` (119 MB) — **kotak dipakai bersama** |
| Proses kita | `rumahpoint-cloud` 1 worker gunicorn; `rumahpoint-web` 2 worker |
| Dependensi | Python 3.12.3 · sklearn 1.9.0 · numpy 2.5.2 · pandas 3.0.5 · joblib 1.6.0 · **tanpa matplotlib** |
| `web/static/` | **belum ada** di server |

### 2.2 Data dan model: identik dengan mesin kerja

| Objek | Bukti | Status |
|---|---|---|
| Isi `properti` | md5 `fbc0d272a084faecc0a6f99f93108b3a`, 64.650 baris, 595 `lokasi`, `manual-web` = 0 | **sama** |
| `price_regression.joblib` | sha256 `467f9e9e6ad8dda2…` (1.028.207.610 byte) | **byte-identik** |
| `kategori_classifier.joblib` | sha256 `0911032297d797e4…` (495.803.826 byte) | **byte-identik** |
| `meta.json` | beda byte, hash kanonik `4d680316df854264` (JSON ter-sortir) | **isi sama** |
| `sklearn` | 1.9.0 di kedua mesin | **sama** |

Kesimpulan yang bisa dipakai: artefak yang diukur di laptop **adalah** artefak yang melayani user.
Perbedaan versi `numpy`/`pandas`/`joblib` hanya minor dan versi `python` berbeda (3.12 vs 3.14),
tetapi `sklearn` — penentu kompatibilitas *pickle* — sama persis.

### 2.3 Empat ketidaksesuaian yang ditemukan (dua pertama dibereskan 29 Okt)

1. **Kode cloud yang berjalan bukan kode di repo.** ✅ **Dibereskan 29 Okt 2026.** Checkout di
   `/opt/rumahpoint` ada di `7cac1b7` (merge PR #7) + `5f73080`, tertinggal dari cabang yang memuat
   `261a53f`, `0d350a1`, `bde087e`; `/predict` membalas `{"tier":1, "peringatan":"aman", ...}` (skala
   tier lama 1–5). Kini kode disalin manual via `scp` (repo privat, VPS tanpa kredensial GitHub),
   kedua layanan di-`pm2 restart`, dan `/predict` membalas `cukup_data` + satu kalimat `peringatan`.
   **Ditutup 29 Okt 2026:** kunci SSH dipasang, URL remote dialihkan ke SSH, PR #9 di-merge, dan server
   di-`pull` ke **`6747cd7`** — working tree bersih dan joblib keluar dari index git (`121bf48`).
2. **`cloud_ml/model/cakupan_wilayah.json` tidak ada di server.** ✅ **Dibereskan 29 Okt 2026** —
   ikut diunggah (9.977 B, sha256 `e3c2e17c…`). Verifikasi: `Surabaya` → `cukup_data: true`;
   `Kendari` (98 baris) → `false` + peringatan; nama tak dikenal → `false` + peringatan.
3. **Mobile tidak membaca field peringatan API.** `prediction_model.dart` hanya memetakan
   `confidence`, `rentang_bawah/atas`, dan estimasi; tidak ada `cukup_data` maupun `peringatan`.
   Peringatan cakupan di aplikasi berasal dari aset `wilayah.json`, **bukan** dari respons API.
   Dokumentasi tidak boleh menyebut API sebagai sumber peringatan.
4. **Model di repo ≠ model di server.** Git menandai kedua `.joblib` sebagai `M`; yang ter-commit
   ±85 MB, yang berjalan ±1,5 GB. Ini kondisi lama (22 Okt sudah dicatat), belum dibereskan.

---

## 3. Arsitektur: tiga lapis, web tetap "bodoh"

```
[offline: laptop]                                    [artefak]                          [web: hanya baca]
ml/perbandingan.py  ──latih kandidat──────────►  ml/perbandingan_model.json   ──►
ml/laporan.py       ──hitung + gambar SVG─────►  web/static/dokumentasi/*.svg  ──►  GET /dokumentasi
                                                 web/static/dokumentasi.json
```

Aturan yang tidak boleh dilanggar:

- `web/requirements.txt` tetap **`flask` + `flask-cors`** saja. Tidak ada `pandas`, `sklearn`,
  `joblib`, atau `matplotlib` di proses web.
- Tidak ada rute web yang memanggil `train.py`, membaca CSV dataset, atau menghitung statistik
  dari tabel `properti` untuk kebutuhan dokumentasi. Yang boleh: membaca JSON/SVG statis dan
  menghitung `COUNT(*)` untuk **pemeriksaan kesegaran** (lihat §7).
- `ml/perbandingan.py` **tidak** menulis ke `cloud_ml/model/` — hanya JSON metrik. Model produksi
  tidak berubah karena perbandingan.
- `ml/laporan.py` membaca DB + artefak model yang **sudah ada**; ia tidak melatih ulang.

Kenapa statis, bukan grafik interaktif: hasilnya deterministik, tidak butuh pustaka grafik di web,
tidak membebani server, dan bisa diperiksa ulang terhadap berkas asalnya.

---

## 4. Isi halaman `/dokumentasi`

| # | Bagian | Isi | Sumber |
|---|---|---|---|
| 1 | Ringkasan model | tanggal latih, baris latih/uji, 6 fitur, metrik kepala, cap versi | `metrics.json`, `meta.json` |
| 2 | **Mengapa Random Forest** | tabel perbandingan + alasan kelayakan (waktu latih, ukuran, latensi, tanpa GPU) | **baru** |
| 3 | Data & sumber | **6 sumber**, baris per sumber, lisensi, cap 2000/kota, sebaran provinsi | DB + `dataset/README.md` |
| 4 | **Jejak praproses** | tabel langkah dengan angka sebelum→sesudah + contoh baris yang dibuang | DB + model |
| 5 | Visualisasi | lihat §5 | DB + model |
| 6 | Evaluasi jujur | p50/p75/p90 galat, pita ±25 % hanya 62 %, 66 kota R² negatif, 118/515 aman | `docs/DISKUSI…` §11–12 |
| 7 | Keterbatasan & cara memperbarui | usia_bangunan campur satuan, 151 pasang ejaan ganda, langkah regenerasi | `docs/` |

---

## 5. Jejak praproses + visualisasi yang wajib ada

Semua angka **dihitung saat ekspor**, tidak diketik ke templat.

**Tabel langkah (bagian 4):**

1. Sumber mentah → union: 64.650 baris, 595 nama lokasi.
2. Parsing angka dari teks (`"68.0 m2"` → 68); contoh 39 baris `luas_m2 = 1.0` yang gagal parsing.
3. Buang baris tanpa harga/luas yang valid (jumlah dihitung saat ekspor).
4. Label kategori: `Mahal` bila `harga ≥ median` **per ejaan lokasi** (bukan per kota resmi).
5. Filter ekor: 167 baris (0,26 %) → **64.483 dilatih**; tampilkan 5 contoh terburuk.
6. Imputasi median: `luas_bangunan` = 63,0; `usia_bangunan` = 2010 (59.861 baris kosong).
7. `log10(harga)` + OneHot `lokasi`: 578 kategori dikenal dari 595 nama.
8. Split 80/20 → **51.586 latih / 12.897 uji**.

**Ketidakcocokan yang harus diselaraskan:** dokumen sekarang menyebut **12.930 baris uji**, yang
tepat 20 % dari **64.650** (data sebelum filter). 20 % dari 64.483 = **12.897**. Jadi angka bentuk
galat di `docs/DISKUSI…` §11–12 berasal dari pembagian **sebelum** filter ekor. Ekspor wajib
menulis angka yang dipakai run itu, bukan menyalin 12.930.

**Grafik minimal (SVG, dibuat `ml/laporan.py`):**

1. Histogram `harga` asli vs `log10(harga)` — alasan transformasi.
2. Sebaran `luas_m2`/`luas_bangunan` + garis median imputasi.
3. Baris per wilayah (skala log) + garis 100 → 118 aman, 112 nol.
4. Kurva belajar (n per wilayah vs galat) — dasar ambang 100.
5. Scatter prediksi vs aktual + histogram rasio galat (p50 1,18×, p90 2,06×).
6. Confusion matrix klasifikasi (5.748 / 873 / 877 / 5.432).
7. Feature importance RF.
8. Bar chart perbandingan model (§6).

---

## 6. Perbandingan model

Aturan keadilan:

- Pembagian data **sama persis** dengan `train.py` (`test_size=0.2`, `random_state=42`).
- Praproses sama; model berbasis jarak/margin boleh memakai `StandardScaler` **di dalam pipeline**,
  dan perbedaan itu **ditulis di tabel** (jangan disembunyikan).
- `RandomForest` yang dibandingkan = konfigurasi produksi (`n_estimators=300`), bukan versi yang
  dinaikkan demi menang.
- Hasil ditulis ke `ml/perbandingan_model.json`; **tidak** mengganti model produksi.

| Tugas | Kandidat | Catatan kelayakan pada 51 ribu baris |
|---|---|---|
| Regresi | `LinearRegression` | sudah ada: R² 0,0002 · MAE Rp 2,62 M |
| Regresi | `SVR` RBF | kuadratik → harus subsampel (mis. 10 ribu) atau `LinearSVR`; **sebutkan di tabel** |
| Klasifikasi | `KNeighborsClassifier` | 595 dimensi OneHot membuat jarak didominasi kota |
| Klasifikasi | `GaussianNB` | asumsi normalitas; fitur skew berat |
| Klasifikasi | `SVC` | akurat tetapi latih/prediksi mahal; `predict_proba` tambah beban |
| Tambahan murah | `DecisionTree` tunggal | *ablation*: membuktikan keunggulan berasal dari ansambel |
| Garis bawah | `DummyClassifier(most_frequent)` | **51,2 %** — pembanding wajib untuk akurasi 86,47 % |
| Tambahan | `HistGradientBoosting` | bukan dari jobsheet; sering mengalahkan RF di data tabel |

**Kalau ada yang mengalahkan RF:** laporkan apa adanya. Jangan memilih RF lebih dulu lalu menyusun
tabel untuk membenarkannya. Penggantian model produksi adalah keputusan terpisah (butuh satu kali
latih ulang + unggah empat artefak + build ulang APK untuk bendera wilayah).

---

## 7. Provenance (supaya "hasilnya sama" bisa diperiksa)

`dokumentasi.json` wajib memuat:

- `dibuat_pada`, `mesin` (`platform.node()`), `python`, `sklearn`, `numpy`, `pandas`, `joblib`;
- `sha256` kedua joblib + `meta.json`, `md5` isi tabel `properti`, jumlah baris, jumlah lokasi;
- `split` (`test_size`, `random_state`), `n_latih`, `n_uji` **hasil hitung**;
- `catatan`: "dijalankan di laptop; data & artefak identik dengan VPS (hash di atas)".

Opsional tapi murah: rute web membandingkan `dokumentasi.json.jumlah_baris` dengan
`SELECT COUNT(*) FROM properti` dan menampilkan spanduk "dokumentasi lebih lama dari data" bila
berbeda. Ini **bukan** praproses — hanya penghitung.

---

## 8. Keputusan yang sudah diambil

| Keputusan | Alasan |
|---|---|
| Dokumentasi dihasilkan **offline**, web hanya membaca | memenuhi batasan dosen; dependensi web tetap ramping |
| Pelatihan & perbandingan di **laptop**, bukan VPS | data + artefak + sklearn terbukti identik (§2.2); VPS 2 vCPU/4 GB, swap penuh, dipakai proyek lain |
| Artefak dokumentasi diunggah sebagai berkas statis (ratusan KB) | tidak membebani RAM/CPU server; tidak perlu matplotlib di VPS |
| Angka **dihasilkan**, bukan diketik | mencegah terulangnya angka R² 0,85/93,3 % yang tertinggal di UI |
| Perbandingan tidak mengubah model produksi | menjaga aturan satu-kali-latih |

---

## 9. Keputusan yang belum diambil

1. Halaman `/dokumentasi` **publik** atau hanya admin? (usulan: publik, ditautkan dari landing)
2. Cakupan pembanding: cukup yang ada di jobsheet, atau ditambah `DecisionTree` +
   `HistGradientBoosting` + `DummyClassifier`?
3. ~~**Deploy dulu atau tandai versi?**~~ **Sudah diambil 29 Okt 2026:** kode cloud dan
   `cakupan_wilayah.json` dideploy lebih dulu (prosedur: `docs/DEPLOY-VPS.md` §7), diverifikasi lewat
   `ml.soraven.web.id` dan cabangnya kemudian di-merge (PR #9 → `6747cd7`). Provenance halaman cukup
   menyebut commit **`6747cd7`** sebagai kode yang berjalan.
4. Pelatihan ulang model produksi (untuk menghapus 167 baris ekor dari DB dan menormalkan ejaan)
   tetap **di luar** pekerjaan ini.

---

## 10. Urutan kerja & definisi selesai

1. `ml/perbandingan.py` → `ml/perbandingan_model.json`. **Selesai bila** semua kandidat memakai split
   yang sama, tiap baris tabel mencantumkan waktu latih + catatan praproses, dan RF produksi
   disertakan sebagai pembanding.
2. `ml/laporan.py` → `web/static/dokumentasi/{dokumentasi.json,*.svg}`. **Selesai bila** angka di JSON
   sama dengan `metrics.json` (dicek otomatis), dan provenance §7 terisi.
3. Rute `/dokumentasi` di `web/app.py`. **Selesai bila** halaman tampil tanpa mengimpor pustaka ML,
   tidak ada rute yang memicu pelatihan, dan spanduk kesegaran data bekerja.
4. Unggah artefak + deploy. **Selesai bila** hash yang ditampilkan halaman sama dengan hash berkas
   di server, dan `/predict` masih membalas normal.

---

## 11. Pagar (jangan dilanggar)

- Jangan jalankan `database/seed.py` atau `ml/train.py` tanpa persetujuan eksplisit.
- Empat artefak produksi (`price_regression.joblib`, `kategori_classifier.joblib`, `meta.json`,
  `cakupan_wilayah.json`) harus dari **satu kali pelatihan** dan diunggah bersamaan.
- Jangan `git add -A` / `git add .`: joblib 1,5 GB dan `*.db.bak-*` akan ikut.
- Jangan menaruh kredensial/`.env` di halaman dokumentasi; provenance hanya hash dan versi.
- Angka di halaman tidak boleh diketik manual dari dokumen ini — dokumen ini hanya mencatat **apa
  yang harus dihitung**.

---

## 12. Rujukan

- `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §11–13 — bentuk galat, filter ekor, cacat `usia_bangunan`.
- `docs/HASIL-AUDIT-DAN-TEMUAN-2026-10-22.md` T5/T6/T7 — artefak ganda, angka yang harus barengan.
- `docs/DEPLOY-VPS.md` — langkah deploy, kini diperbarui dengan fakta 29 Okt.
- `ml/train.py`, `ml/build_wilayah.py`, `cloud_ml/app.py`, `web/app.py` — kode yang akan disentuh.

# Audit Kecocokan ML di VPS Rumah Point

- Tanggal audit: 17 November 2026, 13.59 UTC
- Host: `root@143.20.199.50:46322`
- Direktori: `/opt/rumahpoint`
- Commit: `358664b81a9e75f45ab5844169a2968b23c8f784` (`main`)
- Sifat audit: read-only. Tidak ada kode, data, model, konfigurasi, atau layanan yang diubah.
- API sedang tidak berjalan saat audit, jadi verifikasi dilakukan langsung ke artefak model dan database, bukan melalui `/predict`.

## Ringkasan

Pelatihan di VPS selesai dan artefaknya konsisten dengan `ml/metrics.json` yang dihasilkan VPS. Regresi menghasilkan R² 0,5151 dan klasifikasi 0,8663. Angka ini sedikit berbeda dari dokumentasi yang sedang dipublikasikan karena dokumentasi dibuat dari artefak lokal lama, bukan dari artefak VPS yang sekarang.

Tiga masalah paling penting:

1. Dokumentasi dan provenance di web sudah basi. Hash model, hash database, tanggal, dan beberapa metrik tidak cocok dengan artefak VPS.
2. Ada satu wilayah yang dilaporkan aman tetapi model tidak benar-benar mengenalnya, yaitu Banyu Asin. Jumlah 118 wilayah aman di aset turun menjadi 117 di level kategori model.
3. Ada ketidakcocokan perlakuan `luas_bangunan` antara pelatihan dan API. Pelatihan mempertahankan nilai 0, sedangkan API mengubah 0 menjadi median 63. Fitur ini menyumbang 45,94% importance, jadi perbedaannya perlu ditangani sebelum produksi.

Kualitas data juga perlu dicatat. Masih ada harga Rp1, luas bangunan 9,8 miliar m², kamar 405 juta, dan sekitar 8.471 baris duplikat nilai. Metrik saat ini dihitung dengan split acak biasa, sehingga duplikat bisa bocor dari data latih ke data uji dan membuat metrik terlihat lebih baik dari kemampuan model sebenarnya.

Kesimpulan: model cukup untuk demo PBL dan pengembangan internal, tetapi belum layak disebut siap produksi publik sebelum temuan P0 di bagian akhir diperbaiki.

## 1. Inventaris Artefak dan Provenance

### 1.1 Lingkungan VPS

| Komponen | Nilai |
|---|---|
| Python | 3.12.3 |
| scikit-learn | 1.9.0 |
| numpy | 2.5.2 |
| pandas | 3.0.5 |
| joblib | 1.6.0 |
| Flask | 3.1.3 |
| Git commit | `358664b` |
| Database | `database/properti.db` |
| Model | `cloud_ml/model/price_regression.joblib`, `kategori_classifier.joblib` |

### 1.2 Artefak yang benar-benar ada di VPS

| Berkas | Ukuran | Waktu | SHA-256 |
|---|---:|---|---|
| `price_regression.joblib` | 974 MB | 17 Nov 13.28 UTC | `5bde3eca...` |
| `kategori_classifier.joblib` | 445 MB | 17 Nov 13.28 UTC | `b2de306a...` |
| `meta.json` | 15 KB | 17 Nov 13.28 UTC | `400b6a5a...` |
| `cakupan_wilayah.json` | 11 KB | 17 Nov 13.33 UTC | `29635e4a...` |
| `ml/metrics.json` | kecil | 17 Nov 13.28 UTC | `3a78b1dd...` |
| `database/properti.db` | 21 MB | 16 Nov 23.49 UTC | MD5 `af93292a...` |
| `ml/perbandingan_model.json` | kecil | 17 Nov 13.11 UTC | `83eaef44...` |

`meta.json`, `cakupan_wilayah.json`, database, dan aset `mobile/assets/data/wilayah.json` tidak berubah terhadap commit `358664b`. `ml/metrics.json` berubah dan masih belum di-commit. Kedua joblib tidak masuk git karena diabaikan.

### 1.3 Provenance yang diklaim dokumentasi

`web/static/dokumentasi/dokumentasi.json` dibuat 11 November 2026 pukul 18.22 UTC dengan klaim:

- Dihitung di laptop pada Python 3.14.6, numpy 2.4.6, pandas 3.0.3, joblib 1.5.3, scikit-learn 1.9.0.
- Hash regresi `2fe4feb0...`, klasifikasi `5f5e6798...`, meta `a7b19097...`.
- Hash database `97c40ae5...`.

Hash dan versi itu tidak cocok dengan artefak VPS sekarang. Dokumentasi juga tidak dibuat ulang di VPS. `ml/perbandingan_model.json` dibuat 11 November dan masih membawa provenance laptop yang sama, jadi angka pembanding di web juga bukan hasil VPS.

Kesimpulan provenance: model yang melayani user sekarang dan dokumentasi yang menjelaskan model berasal dari dua kejadian pelatihan yang berbeda.

## 2. Kecocokan Data dan Metadata

### 2.1 Angka dasar

| Pemeriksaan | Hasil |
|---|---|
| Baris database | 64.483 |
| Baris dilatih | 64.483 |
| Baris dibuang filter ekor saat latih | 0 |
| Kota dengan data | 446 |
| Baris di tabel `cities` | 758 |
| Kategori encoder lokasi | 434 |
| Sumber | FLUS 39.356; 99.co 14.286; rumah123 8.795; uas-properti 1.528; ColectDataRumah 200; Pinhome 318 |
| Kategori | 32.823 Mahal, 31.660 Murah |
| Median `luas_m2` | 98 |
| Median `luas_bangunan` | 63 |
| Median `jumlah_kamar` | 2 |
| Median `jumlah_kamar_mandi` | 2 |
| Median `usia_bangunan` | 9 |

Total per sumber cocok persis dengan dokumentasi. Distribusi kategori juga seimbang.

### 2.2 Pemeriksaan konsistensi yang lulus

- Median di `meta.json` cocok dengan median database.
- Jumlah baris per kota di `meta.json:city_tiers` cocok dengan database. Tidak ada kota yang jumlahnya berbeda.
- Label `kategori_harga` cocok dengan aturan median per kota. Tidak ada kota yang ambangnya berbeda.
- Skema fitur model cocok dengan `meta.json`: 5 fitur numerik dan 1 fitur kategorikal `lokasi`.
- Pipeline regresi dan klasifikasi dapat dimuat ulang di VPS dan mereproduksi metrik yang tertulis di `ml/metrics.json`.
- `meta.json` dan `cakupan_wilayah.json` konsisten dengan aset 515 kabupaten/kota. Menjalankan `build_wilayah.py --cek` tidak mengubah satu bendera pun.

Bagian ini penting: artefak model dan database yang sekarang saling cocok. Masalah utamanya bukan model gagal dimuat, melainkan dokumentasi, cakupan, dan kualitas data.

### 2.3 Kualitas data yang perlu diketahui

Nilai hilang:

| Kolom | Hilang | Persentase |
|---|---:|---:|
| `usia_bangunan` | 59.744 | 92,65% |
| `luas_bangunan` | 1.592 | 2,47% |
| `jumlah_kamar` | 1.475 | 2,29% |
| `jumlah_kamar_mandi` | 1.229 | 1,91% |

Nilai ekstrem dan tidak masuk akal:

| Temuan | Jumlah |
|---|---:|
| `luas_bangunan` sama dengan 0 | 121 |
| `usia_bangunan` sama dengan 0 | 311 |
| `usia_bangunan` sama dengan 10 | 132 |
| `luas_bangunan` lebih besar dari `luas_m2` | 12.780 |
| `luas_bangunan` lebih dari 10 kali `luas_m2` | 16 |
| `luas_bangunan` lebih dari 1 juta m² | 5 |
| `luas_m2` lebih dari 1 juta m² | 1 |
| `jumlah_kamar` lebih dari 20 | 135 |
| `jumlah_kamar` lebih dari 100 | 8 |
| `jumlah_kamar_mandi` lebih dari 20 | 95 |
| `jumlah_kamar_mandi` lebih dari 100 | 3 |
| `harga` kurang dari Rp1 juta | 255 |
| `harga` kurang dari Rp100 ribu | 222 |
| `harga` lebih dari Rp100 miliar | 22 |

Contoh baris yang lolos filter pelatihan:

- Kabupaten Buleleng, `luas_m2` 70.000.000, `luas_bangunan` 0, kamar 0, harga Rp70.
- Surabaya, `luas_bangunan` 9.876.543.000, harga Rp750 juta.
- Bukittinggi, `luas_m2` 125.600, `luas_bangunan` 8.000.000, harga Rp189 miliar.
- Beberapa baris dengan `jumlah_kamar` sampai 405.000.000 dan `jumlah_kamar_mandi` sampai 934.000.000.

Filter `ml/train.py` hanya membuang `luas_m2 < 10` atau `harga / luas_m2 > 1e8`. Baris di atas lolos karena masih memenuhi ambang itu. Dampaknya tidak besar untuk rata-rata, tetapi cukup untuk membuat prediksi ekstrem pada input yang mirip.

Sebaran harga per m²:

| Persentil | Nilai |
|---|---:|
| p1 | Rp577.219 |
| median | Rp6.906.667 |
| p99 | Rp48.000.000 |
| p99,9 | Rp79.757.992 |

### 2.4 Duplikat dan independensi baris

Pemeriksaan duplikat nilai tanpa memakai kolom sumber:

- 13.453 baris berada dalam 4.982 kelompok.
- Ada 8.471 baris berlebih.

Dengan kolom sumber ikut diperhitungkan:

- 11.160 baris dalam 4.004 kelompok.
- Ada 7.156 baris berlebih.

Rincian tambahan:

- 1.309 kelompok duplikat berasal dari sumber berbeda, dengan 2.022 baris berlebih.
- FLUS saja menyumbang 7.260 baris dalam 2.514 kelompok, dengan 4.746 baris berlebih.

Angka ini bukan bukti bahwa semuanya adalah rumah yang sama. Dua rumah bisa punya luas, kamar, dan harga yang kebetulan sama. Tetapi database tidak menyimpan ID listing, URL, atau nomor unit, jadi identitas baris tidak bisa dipastikan dari data yang ada. Yang bisa dipastikan: split 80/20 dilakukan secara acak, sehingga baris dengan nilai identik berpeluang masuk ke data latih dan data uji sekaligus. Metrik R² dan MAE saat ini belum bebas dari kebocoran itu.

Dokumentasi menyebut data uji sebagai "uji bersih". Istilah itu hanya berarti baris ekstrem sudah dibuang, bukan berarti duplikat sudah dihilangkan. Perbedaan ini perlu ditulis jujur di laporan.

### 2.5 Ejaan provinsi dan tabel data dokumentasi

Tabel jumlah data per provinsi di `dokumentasi.json` tidak cocok dengan database VPS. Contoh:

| Provinsi | Dokumentasi | Database VPS |
|---|---:|---:|
| DKI Jakarta | 2.621 | 2.664 |
| Jawa Barat | 17.957 | 17.909 |
| Banten | 8.330 | 8.373 |
| Sulawesi Selatan | 2.131 | 2.173 |
| Sumatera Utara | 1.533 | 1.578 |

Penyebab utamanya adalah ejaan provinsi yang tidak seragam:

- `Jakarta` 1.336 baris, `DKI Jakarta` 1.285 baris, `Dki Jakarta` 43 baris.
- `Daerah Istimewa Yogyakarta` 642 baris dan `DI Yogyakarta` 324 baris.
- `Tidak Diketahui` 85 baris.

Ini tidak mengubah fitur model karena model memakai `lokasi` kanonik, bukan provinsi. Tetapi tabel statistik di web dan laporan bisa berbeda dari database jika dibaca apa adanya.

## 3. Model dan Metrik

### 3.1 Konfigurasi model

- Regresi: `RandomForestRegressor`, 300 pohon, `random_state=42`, `max_depth=None`, `min_samples_leaf=1`, `max_features=1.0`.
- Klasifikasi: `RandomForestClassifier`, 300 pohon, `random_state=42`, `max_features='sqrt'`.
- Target regresi: `log10(harga)`, dikembalikan dengan `10**prediksi`.
- Target klasifikasi: `Murah` atau `Mahal`.
- Preprocessing: 5 fitur numerik ditambah one-hot encoding `lokasi`.
- Jumlah fitur setelah encoding: 439, terdiri dari 5 numerik dan 434 kategori lokasi.

Feature importance regresi yang paling besar:

| Fitur | Importance |
|---|---:|
| `luas_bangunan` | 0,4594 |
| `luas_m2` | 0,2353 |
| `jumlah_kamar_mandi` | 0,0464 |
| `lokasi_Batam` | 0,0341 |
| `jumlah_kamar` | 0,0255 |
| `usia_bangunan` | 0,0042 |

`luas_bangunan` mendominasi. Ini yang membuat ketidakcocokan nilai 0 antara pelatihan dan API menjadi penting.

### 3.2 Metrik regresi pada artefak VPS

| Metrik | Nilai |
|---|---:|
| R² | 0,5151 |
| MAE log10 | 0,1548 |
| MAE rupiah | Rp626.073.852 |
| RMSE log10 | 0,4496 |
| RMSE rupiah | Rp3.312.227.620 |

Profil galat pada 12.897 baris uji:

| Pemeriksaan | Nilai |
|---|---:|
| Rasio error median | 1,184 kali |
| p75 | 1,4726 kali |
| p90 | 2,0731 kali |
| p95 | 2,7431 kali |
| p99 | 11,4257 kali |
| Prediksi meleset lebih dari 2 kali | 11,1% |
| Prediksi meleset lebih dari 3 kali | 4,16% |
| Harga asli masuk rentang ±25% | 61,56% |

Artinya, rentang `harga × 0,75` sampai `harga × 1,25` yang ditampilkan aplikasi hanya menutupi 61,56% harga asli. Rentang itu terlihat rapi, tetapi belum menjadi interval kepercayaan yang jujur.

### 3.3 Metrik per kota

`regression_by_city` berisi 222 kota. Sebanyak 259 baris uji tidak masuk tabel karena kotanya punya kurang dari 5 baris uji.

Ada 36 kota dengan R² negatif. Model lebih buruk daripada sekadar menebak rata-rata pada kota-kota itu. Contoh:

| Kota | R² | n |
|---|---:|---:|
| Kabupaten Sukoharjo | -89,7679 | 95 |
| Kabupaten Aceh Selatan | -45,3383 | 5 |
| Bontang | -13,7296 | 8 |
| Nusa Tenggara Timur | -11,29 | 5 |
| Kabupaten Karimun | -9,76 | 18 |

Dokumentasi lama mencatat 35 kota negatif, sedangkan artefak VPS menghasilkan 36. Perbedaannya kecil, tetapi tetap menunjukkan dokumentasi belum diperbarui.

### 3.4 Klasifikasi dan kalibrasi

| Metrik | Nilai |
|---|---:|
| Akurasi | 0,8663 |
| Precision weighted | 0,8662 |
| Recall weighted | 0,8663 |
| F1 weighted | 0,8662 |
| Log loss | 0,4201 |
| Brier score kelas Mahal | 0,0965 |
| Rata-rata confidence | 0,8806 |

Confusion matrix:

```
[[5687, 855],
 [ 869, 5486]]
```

Baris pertama adalah kelas Mahal, baris kedua kelas Murah. Komposisi data uji sekitar 6.542 Mahal dan 6.355 Murah, jadi akurasi 86,63% bukan akibat kelas yang timpang.

Model sedikit overconfident. Rata-rata confidence 88,06%, sedangkan akurasi 86,63%. Pada bin confidence 0,90 sampai 1,00, akurasi 96,06% tetapi confidence 97,64%. Selisihnya tidak besar, tetapi angka confidence di aplikasi sebaiknya tidak dibaca sebagai probabilitas yang terkalibrasi sempurna.

### 3.5 Konsumsi memori

Saat model dimuat terpisah:

- Regresi: sekitar 2.143,9 MB RSS.
- Klasifikasi: sekitar 1.084,8 MB RSS.

API memuat keduanya sekaligus. Perkiraan kebutuhan satu worker sekitar 3,2 GB atau lebih. VPS punya RAM 4 GB. Konfigurasi cloud saat ini memakai satu worker, yang memang perlu dipertahankan. Dua worker hampir pasti akan menyebabkan swap penuh atau OOM.

Tidak ditemukan log OOM saat pelatihan. Pelatihan selesai, tetapi memori API tetap menjadi risiko operasional.

## 4. Kecocokan Cakupan Wilayah

`cloud_ml/model/cakupan_wilayah.json` berisi 403 nama entitas dengan total 63.489 baris. Aset mobile berisi 515 kabupaten/kota. Dari jumlah itu:

- 112 entitas tidak punya data sama sekali.
- 118 entitas ditandai `didukung=true` oleh `build_wilayah.py`.
- Model hanya punya 117 kategori lokasi dengan n minimal 100.

Selisih satu berasal dari Banyu Asin. Aset menulis satu entitas `Banyu Asin`, sedangkan data latih punya dua ejaan:

- `Kabupaten Banyuasin` 78 baris.
- `Banyuasin` 39 baris.

Keduanya dijumlahkan menjadi 117 sehingga lolos ambang 100. Tetapi model melihat dua kategori terpisah, dan kategori terbesarnya hanya 78 baris. Artinya, API akan menjawab `cukup_data=true` untuk Banyu Asin, padahal model tidak punya satu kategori pun yang mencapai 100 baris.

Ini bukan sekadar masalah tampilan. Ini perbedaan antara "cukup data menurut aset" dan "cukup data menurut model". Perbaikannya ada di hulu, yaitu menyatukan ejaan di `seed.py`, atau mengubah `build_wilayah.py` supaya menghitung per kategori model, bukan per entitas aset yang sudah digabung.

Masalah cakupan lain:

- 34 nama di data latih tidak ada di daftar 515, total 994 baris.
- 27 di antaranya adalah nama setingkat provinsi, total 936 baris, dan tidak bisa dipilih user.
- 7 nama sisanya, total 58 baris, bukan provinsi dan perlu dibersihkan.
- 9 entitas menampung dua nama model, total 565 baris.
- Hanya 117 dari 118 entitas `didukung` yang punya kecocokan persis di encoder. Banyu Asin adalah pengecualiannya.

Dari 446 kota di `meta.json`, 12 kota tidak masuk encoder karena hanya punya 1 baris dan barisnya jatuh ke data uji:

Bima, Kabupaten Aceh Tenggara, Kabupaten Barito Selatan, Kabupaten Bener Meriah, Kabupaten Bone Bolango, Kabupaten Empat Lawang, Kabupaten Halmahera Barat, Kabupaten Landak, Kabupaten Merangin, Kabupaten Parigi Moutong, Kabupaten Pasaman Barat, dan Mesuji.

Semua kota itu n<100 dan seharusnya mendapat peringatan `cukup_data=false`. Namun, peringatan di aplikasi mobile berasal dari aset `wilayah.json`, bukan dari API. Jadi konsistensi 118 versus 117 tetap perlu dijelaskan di dokumentasi pengguna.

## 5. Kecocokan Dokumentasi dan Tampilan

### 5.1 Angka yang berbeda

| Sumber | R² | MAE | RMSE | >3 kali | Cakupan ±25% | Kota R² negatif |
|---|---:|---:|---:|---:|---:|---:|
| `ml/metrics.json` VPS | 0,5151 | Rp626.073.852 | Rp3.312.227.620 | 4,16% | 61,56% | 36 |
| `dokumentasi.json` | 0,5142 | Rp626.083.067 | Rp3.318.504.230 | 4,19% | 62,15% | 35 |
| `README.md` | 0,5142 | Rp626 juta | tidak disebut | 4,19% | 62,15% | tidak disebut |
| FAQ mobile | 0,514 | tidak disebut | tidak disebut | tidak disebut | tidak disebut | tidak disebut |

Selisihnya kecil, tetapi provenance-nya berbeda. Dokumentasi tidak dihitung dari artefak yang sekarang ada di VPS. Kalau angka di web dipertahankan, web akan menjelaskan model yang berbeda dari model yang dipakai aplikasi.

### 5.2 Hash dan tanggal

Dokumentasi membawa hash regresi `2fe4feb0...`, klasifikasi `5f5e6798...`, meta `a7b19097...`, dan database `97c40ae5...`. Artefak VPS sekarang memakai hash `5bde3eca...`, `b2de306a...`, `400b6a5a...`, dan database `af93292a...`.

Ini bukan perbedaan kosmetik. Hash adalah bukti bahwa dokumentasi dan model berasal dari satu kali pelatihan. Sekarang bukti itu tidak ada.

### 5.3 Tabel provinsi

Tabel provinsi di `dokumentasi.json` juga tidak cocok dengan database. Contoh yang sudah disebut di bagian 2.5: DKI Jakarta, Jawa Barat, Banten, Sulawesi Selatan, dan Sumatera Utara. Penyebabnya kombinasi data lama dan ejaan provinsi ganda.

### 5.4 Dampak ke web dan mobile

`web/app.py` membaca `web/static/dokumentasi/dokumentasi.json` secara read-only. Karena itu, selama file itu belum dibuat ulang, halaman `/dokumentasi` akan menampilkan angka lama. Saat audit, PM2 untuk web dan cloud sedang stopped, jadi halaman itu belum bisa diakses. Setelah dinyalakan, masalah angka lama akan langsung terlihat.

FAQ mobile menyebut R² 0,514 dan akurasi 86,6%. Ini masih dekat dengan angka VPS, tetapi tidak persis. README memakai angka yang lebih lengkap dan juga masih memakai angka dokumentasi lama.

## 6. Kecocokan API dengan Pelatihan

### 6.1 Yang sudah cocok

- Nama dan urutan fitur di `cloud_ml/app.py` sama dengan `ml/train.py`.
- Imputasi `luas_bangunan` kosong memakai median dari `meta.json`.
- Normalisasi `Jak. Utara` menjadi `Jakarta Utara` tetap ada.
- `cukup_data` memakai ambang 100 yang sama dengan generator aset.
- Model regresi dan klasifikasi dimuat dari direktori yang sama.

### 6.2 Ketidakcocokan `luas_bangunan = 0`

`ml/train.py` mengisi nilai hilang dengan median, tetapi mempertahankan nilai 0 sebagai nilai sah. Ada 121 baris dengan `luas_bangunan=0` yang ikut melatih model.

`cloud_ml/app.py` memperlakukan 0 sebagai "kosong" dan menggantinya dengan median 63. Artinya, model tidak pernah melihat nilai 0 saat melayani user, padahal ia belajar dari 121 baris bernilai 0. Karena `luas_bangunan` adalah fitur paling penting, perbedaan ini perlu disatukan. Pilihannya: ubah 0 menjadi median saat pelatihan, atau teruskan 0 saat inferensi. Jangan biarkan dua perlakuan berbeda.

### 6.3 Validasi input

API hanya memeriksa field wajib kosong atau tidak. Belum ada validasi:

- angka negatif,
- angka tak hingga atau `NaN`,
- `luas_m2` di bawah 10,
- `luas_bangunan` yang tidak masuk akal,
- `jumlah_kamar` dan `jumlah_kamar_mandi` yang ekstrem,
- string yang bukan angka.

`float(payload.get("luas_m2", 0) or 0)` akan melempar `ValueError` dan menghasilkan HTTP 500 jika input berupa teks. API publik sebaiknya menolak input seperti itu dengan 400 dan pesan yang jelas.

### 6.4 Cakupan dan lokasi

`cukup_data` dihitung dari `cakupan_wilayah.json`. Karena Banyu Asin dihitung sebagai satu entitas gabungan, API akan memberi `cukup_data=true` meskipun model tidak punya kategori dengan n≥100 untuk nama itu.

Dua belas kota yang tidak ada di encoder akan diperlakukan sebagai kategori tak dikenal. OneHotEncoder memakai `handle_unknown="ignore"`, jadi prediksi tetap keluar, tetapi tanpa sinyal lokasi. Semua kota itu n<100, jadi peringatan tetap muncul. Ini perilaku yang bisa diterima untuk demo, asalkan dijelaskan.

### 6.5 Confidence dan CORS

`confidence` adalah probabilitas maksimum classifier. Kalibrasinya sedikit terlalu tinggi, jadi angka itu lebih tepat disebut skor keyakinan model, bukan peluang benar yang terkalibrasi.

`CORS(app)` terbuka untuk semua origin. Untuk endpoint prediksi publik ini bukan celah kritis, tetapi tetap membuka kemungkinan pemakaian dari situs lain. Belum ada rate limit atau autentikasi. Untuk demo PBL ini masih bisa diterima, untuk produksi perlu dibatasi.

## 7. Kondisi Layanan dan Keamanan Operasional

- PM2 untuk `rumahpoint-web` dan `rumahpoint-cloud` sedang stopped.
- Tidak ada proses yang mendengarkan port 8080 atau 8081.
- `/health` dan `/predict` tidak bisa diuji live saat audit.
- Konfigurasi cloud memakai 1 worker Gunicorn. Ini sesuai dengan kebutuhan memori, tetapi tetap dekat dengan batas RAM 4 GB.
- Konfigurasi web memakai 2 worker.
- `ecosystem.config.js` tidak masuk git dan berisi `ADMIN_PASSWORD` dalam bentuk plaintext. Nilainya tidak ditulis di laporan ini. Ini perlu dipindahkan ke environment atau secret manager sebelum produksi.
- `.env` ada dan tidak masuk git. Isinya tidak diperiksa dalam audit ini.
- `cloud_ml/requirements.txt` tidak memakai versi pin dan tidak mencantumkan `gunicorn`, padahal proses produksi memakai Gunicorn dari virtual environment.
- Kedua joblib tidak masuk git. Satu-satunya salinan yang pasti adalah disk VPS. `ml/metrics.json` juga masih belum di-commit.
- Tidak ada manifest pelatihan yang mengikat commit, hash database, hash joblib, versi pustaka, dan metrik dalam satu berkas.

## 8. Status Kesiapan Produksi

| Area | Status | Catatan |
|---|---|---|
| Model dapat dimuat dan memprediksi | Lulus | Regresi dan klasifikasi konsisten dengan `ml/metrics.json` VPS |
| Data dan metadata | Lulus dengan catatan | Median dan jumlah per kota cocok, tetapi ada nilai ekstrem dan duplikat |
| Dokumentasi dan provenance | Gagal | Hash, tanggal, dan beberapa metrik tidak cocok |
| Cakupan wilayah | Gagal untuk satu kasus | Banyu Asin dilaporkan aman tetapi tidak aman di level model |
| Konsistensi pelatihan dan inferensi | Gagal untuk `luas_bangunan=0` | 0 dipertahankan saat latih, diubah menjadi median saat inferensi |
| API publik | Belum siap | Sedang mati, validasi input lemah, CORS terbuka, tanpa rate limit |
| Operasional | Berisiko | Satu worker memakai sekitar 3,2 GB pada RAM 4 GB |
| Keamanan konfigurasi | Perlu diperbaiki | Password admin plaintext di berkas yang tidak masuk git |
| Reproduksibilitas | Lemah | Joblib tidak masuk git, requirements tidak dipin, tidak ada manifest |

Penilaian praktis:

- Untuk demo PBL dan pengembangan internal, model ini bisa dipakai setelah API dinyalakan dan dokumentasi diberi catatan bahwa angkanya berasal dari artefak VPS.
- Untuk produksi publik, belum. Perbaikan P0 di bawah ini perlu selesai lebih dulu.

## 9. Saran Perbaikan

### P0, sebelum layanan dinyalakan lagi

1. Buat manifest pelatihan yang mencatat commit, waktu, hash database, hash joblib, hash `meta.json`, hash `cakupan_wilayah.json`, versi Python dan pustaka, jumlah baris latih/uji, serta metrik. Simpan di `cloud_ml/model/training_manifest.json` dan jangan isi manual.
2. Buat ulang `dokumentasi.json` dari artefak VPS, bukan dari laptop. Semua angka di web harus berasal dari satu sumber yang sama.
3. Perbaiki Banyu Asin. Pilih salah satu: normalkan ejaan di `seed.py` supaya menjadi satu kategori, atau ubah `build_wilayah.py` agar bendera `didukung` dihitung per kategori model. Setelah itu sesuaikan `wilayah.json`, `cakupan_wilayah.json`, dan test yang mengunci angka 118.
4. Samakan perlakuan `luas_bangunan=0` antara pelatihan dan API. Jangan biarkan 0 berarti nilai sah di satu sisi dan nilai hilang di sisi lain.
5. Pindahkan `ADMIN_PASSWORD` dari `ecosystem.config.js` ke environment atau secret manager. Jangan pernah commit berkas yang berisi password.
6. Nyalakan layanan dengan satu worker cloud, lalu pantau RAM dan swap. Jika memori tidak cukup, tambah RAM VPS atau kurangi ukuran model. Jangan menaikkan worker cloud menjadi dua.

### P1, perbaikan data dan evaluasi

1. Bersihkan baris yang jelas tidak masuk akal: harga di bawah Rp1 juta, `luas_m2` di atas 1 juta, `luas_bangunan` di atas 1 juta, kamar di atas 100, dan harga di atas Rp100 miliar. Ukur dampaknya ke metrik sebelum dan sesudah.
2. Tambahkan batas kewarasan untuk `jumlah_kamar` dan `jumlah_kamar_mandi` di `seed.py` dan `train.py`, bukan hanya di API.
3. Simpan ID listing atau URL sumber saat pembentukan union. Tanpa itu, duplikat tidak bisa dibedakan dari rumah yang kebetulan mirip.
4. Evaluasi ulang dengan split yang sadar grup, misalnya berdasarkan sumber atau proyek. Laporkan R² yang lebih jujur sebagai batas bawah. Jangan mengganti angka yang sudah disepakati tanpa persetujuan tim.
5. Normalkan ejaan provinsi di tabel `cities`. Minimal gabungkan `Jakarta`, `DKI Jakarta`, dan `Dki Jakarta`, serta kedua ejaan Yogyakarta.
6. Tambahkan validasi input API: angka harus finite, tidak negatif, dan berada dalam rentang yang masuk akal. Kembalikan 400, bukan 500.

### P2, produksi dan pemeliharaan

1. Pin versi di `cloud_ml/requirements.txt` dan `web/requirements.txt`. Tambahkan `gunicorn` ke requirements cloud.
2. Simpan joblib di artifact storage atau Git LFS dengan hash yang tercatat. Jangan bergantung pada satu disk VPS.
3. Tambahkan health check yang memeriksa model termuat, bukan hanya proses hidup.
4. Tambahkan rate limit dan batasi origin CORS jika API dibuka untuk publik.
5. Kalibrasi classifier atau ganti label `confidence` menjadi skor yang tidak dilebih-lebihkan.
6. Kurangi ukuran model jika RAM tetap menjadi hambatan. Ini keputusan model, bukan perbaikan cepat, jadi jangan dilakukan tanpa persetujuan tim.
7. Dokumentasikan secara eksplisit bahwa metrik saat ini memakai split acak dan belum bebas duplikat. Ini penting agar dosen dan penguji tidak membaca R² 0,5151 sebagai performa bersih.

## 10. Langkah Berikutnya

Urutan yang paling aman:

1. Selama model dan fitur dibekukan, jangan melatih ulang untuk mengejar angka. Perbaiki dulu manifest, dokumentasi, cakupan Banyu Asin, dan perlakuan `luas_bangunan=0`.
2. Jalankan ulang `ml/train.py` hanya jika perbaikan data atau preprocessing sudah disetujui. Setelah itu jalankan `ml/build_wilayah.py`, lalu buat ulang dokumentasi dari artefak yang baru.
3. Nyalakan `rumahpoint-cloud` dengan satu worker, uji `/health` dan `/predict`, lalu pantau RAM dan swap selama beberapa prediksi.
4. Nyalakan `rumahpoint-web`, buka `/dokumentasi`, dan pastikan angka yang tampil sama dengan `ml/metrics.json` VPS.
5. Setelah layanan stabil, baru pertimbangkan perbaikan P1. Jangan mencampur perubahan data, model, dan dokumentasi dalam satu langkah karena akan sulit diketahui mana yang mengubah metrik.

## Penutup

Audit ini tidak mengubah kode, data, model, konfigurasi, atau layanan apa pun. Satu-satunya berkas yang dibuat adalah dokumen ini.

Bukti utama yang perlu diingat:

- Model VPS sekarang menghasilkan R² 0,5151 dan akurasi 0,8663.
- Dokumentasi web masih memakai angka dan hash dari artefak 11 November.
- 118 wilayah aman di aset, 117 di model, dengan Banyu Asin sebagai kasus yang salah dilaporkan.
- `luas_bangunan=0` diperlakukan berbeda saat latih dan saat inferensi.
- API sedang mati, dan satu worker-nya membutuhkan sekitar 3,2 GB pada VPS 4 GB.

Model sudah cukup untuk demonstrasi PBL. Untuk produksi, empat hal pertama di P0 harus selesai lebih dulu.

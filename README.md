# Rumah Point

Rumah Point membantu pengguna memperkirakan harga rumah di Indonesia atau mencari contoh spesifikasi rumah yang mendekati anggaran mereka. Proyek ini merupakan bagian dari PBL Teknik Informatika Polinema semester 5.

Setelah masuk, pilih salah satu menu di Beranda.

| Menu | Yang Anda isi | Hasil |
| --- | --- | --- |
| **Cek harga rumah** | Lokasi, luas tanah dan bangunan, jumlah kamar tidur dan kamar mandi | Estimasi harga, rentang harga, dan kategori Murah atau Mahal di wilayah tersebut |
| **Cari dari budget** | Lokasi dan anggaran dalam rupiah | Hingga tiga contoh spesifikasi rumah. Jika Anda mengisi detail rumah, aplikasi menghitung selisih harganya terhadap anggaran. |

Aplikasi menyimpan riwayat per akun di perangkat dan menyinkronkannya dengan server. Untuk pencarian berdasarkan anggaran, hanya pilihan terdekat yang masuk ke Riwayat. Dari sana, Anda bisa menyaring hasil, membagikan kartu estimasi, atau menyimpan gambarnya ke galeri Android.

## Mencoba aplikasi

Siapkan Flutter 3.47.2, Android SDK, dan emulator atau ponsel Android. Jalankan dari akar repositori.

```sh
cd mobile
flutter pub get
flutter run
```

[Konfigurasi bawaan Flutter](mobile/lib/core/api_config.dart) menghubungkan aplikasi langsung ke dua layanan. Anda bisa melewati instalasi Python jika memakai keduanya.

| Layanan | Alamat bawaan | Tugas |
| --- | --- | --- |
| [Backend web](web/app.py) (`API_URL`) | `https://rumahpoint.soraven.web.id` | Flask dan SQLite mengelola akun, riwayat, data properti, dan panel admin. |
| [Cloud ML](cloud_ml/app.py) (`ML_URL`) | `https://ml.soraven.web.id` | Flutter mengirim spesifikasi langsung ke model melalui `/predict` atau `/recommend-budget`. |

Daftar dengan email dan masukkan kode verifikasi enam digit untuk mulai menggunakan aplikasi.

Untuk mengaktifkan login Google di Android, tambahkan `--dart-define=GOOGLE_SERVER_CLIENT_ID=ID_KLIEN_WEB` ke perintah Flutter. Ganti `ID_KLIEN_WEB` dengan ID klien OAuth web yang sama dengan `GOOGLE_CLIENT_ID` di backend. Ikuti [panduan Google dan email](docs/SETUP-GOOGLE-DAN-EMAIL.md) untuk konfigurasi OAuth Android dan SMTP.

## Menjalankan kedua layanan di komputer sendiri

Gunakan Python 3.12 seperti di [CI](.github/workflows/ci.yml). Buka dua terminal di akar repositori. Buat lingkungan Python sekali dengan `python -m venv .venv`, lalu aktifkan di setiap terminal dengan `.\.venv\Scripts\Activate.ps1` (PowerShell) atau `source .venv/bin/activate` (Bash).

### Backend web di terminal pertama

SQLite menyimpan akun, sesi, riwayat, dan data properti di `database/properti.db`. Git hanya menyertakan CSV dan migrasi untuk membangun database. **Jika Anda sudah memiliki database, ikuti [langkah pembaruan](#memperbarui-instalasi-lama) sebelum menarik perubahan.**

```sh
python -m pip install -r web/requirements.txt -r cloud_ml/requirements.txt pytest
```

**Instalasi baru.** Jalankan perintah ini satu kali untuk membuat skema dan mengisi 64.483 baris properti dari CSV. Menjalankan ulang perintah ini mengganti tabel properti, termasuk entri manual.

```sh
python database/seed.py
```

Untuk membuat admin, tetapkan `ADMIN_PASSWORD` dengan sandi unik minimal 8 karakter di terminal. Atur `ADMIN_EMAIL` dan `ADMIN_USERNAME` bila ingin memilih identitas lain. Pastikan alamat email tersebut milik pengelola. Jika alamat yang dipilih sudah dipakai pengguna, `bootstrap-admin` menaikkan perannya dan mempertahankan sandinya. Lihat [contoh konfigurasi](.env.example). Aplikasi membaca variabel lingkungan dari proses, jadi menyalin berkas saja belum mengatur nilainya.

```sh
python database/auth.py bootstrap-admin
python database/migrate.py --verify
```

Setelah admin dibuat, hapus `ADMIN_PASSWORD` dari lingkungan terminal. Perintah di atas tidak mengganti sandi admin yang sudah ada.

Untuk menguji pendaftaran dan pemulihan sandi tanpa SMTP, jalankan server dalam mode konsol lokal. Kode verifikasi muncul di terminal ini.

```powershell
$env:RP_MAIL_MODE = 'console'
python web/app.py
```

Di Bash, gunakan `RP_MAIL_MODE=console python web/app.py`. Buka [panel admin lokal](http://127.0.0.1:8080/admin/login) untuk mengelola data properti dan pengguna, memeriksa kualitas data, serta melihat visualisasi dan riwayat cek harga atau anggaran.

### Cloud ML di terminal kedua

Git tidak menyertakan kedua berkas `.joblib`. Jika belum punya model, latih dari database yang sudah ada. Setelah mengubah data latih melalui panel admin, ulangi langkah ini dan mulai ulang Cloud ML agar prediksi memakai data baru.

```sh
python ml/train.py
python ml/build_wilayah.py
python ml/build_profil_kota.py
python ml/manifest.py
python ml/manifest.py --cek
```

Jika sudah punya model, gunakan `price_regression.joblib`, `kategori_classifier.joblib`, `meta.json`, `cakupan_wilayah.json`, dan `profil_kota.json` dari satu proses pelatihan di `cloud_ml/model/`. Skrip `ml/build_wilayah.py` juga memperbarui [daftar wilayah Flutter](mobile/assets/data/wilayah.json) agar peringatan di aplikasi sesuai dengan API.

```sh
python cloud_ml/app.py
```

Buka [pemeriksaan layanan ML](http://127.0.0.1:8081/health). Jika model berhasil dimuat, `GET /health` mengembalikan `status` bernilai `ok`.

### Menghubungkan Flutter ke layanan lokal

Buka terminal lain di `mobile/` dan jalankan `flutter pub get` jika belum. Untuk emulator Android, gunakan alamat komputer host berikut.

```sh
flutter run --dart-define=API_URL=http://10.0.2.2:8080 --dart-define=ML_URL=http://10.0.2.2:8081
```

Untuk ponsel Android melalui USB, teruskan kedua port dengan ADB.

```sh
adb reverse tcp:8080 tcp:8080
adb reverse tcp:8081 tcp:8081
flutter run --dart-define=API_URL=http://127.0.0.1:8080 --dart-define=ML_URL=http://127.0.0.1:8081
```

Jika port sudah terpakai, atur `PORT` di terminal layanan terkait. Sesuaikan juga URL Flutter dan port ADB.

## Memperbarui instalasi lama

**Sebelum menarik versi ini**, hentikan layanan yang menulis ke SQLite. Jika `git ls-files database/properti.db` masih menampilkan nama berkas, pembaruan Git dapat menghapus salinan lokal yang dilacak. Jalankan `python database/backup.py`, simpan salinan cadangan di luar repositori, lalu pastikan cadangan dapat dibuka dan jumlah akun serta riwayatnya sesuai. Pertahankan juga konfigurasi layanan di luar Git.

Setelah pembaruan kode, pastikan database aktif masih tersedia. Jika berkas hilang, pulihkan salinan yang sudah diperiksa ke lokasi semula sebelum menjalankan layanan. Jika Git melaporkan konflik, pertahankan data aktif dan selesaikan konflik sebelum melanjutkan. Hindari `seed.py` pada instalasi yang sudah berisi data.

```sh
python database/migrate.py
python database/auth.py bootstrap-admin
python database/migrate.py --verify
```

Gunakan `ADMIN_EMAIL` milik admin yang sudah ada. Jika akun lama masih memakai sandi bawaan versi terdahulu, ganti melalui `python database/auth.py ganti-sandi EMAIL_ADMIN`. Perintah meminta sandi baru secara tersembunyi. Verifikasi data dan mulai ulang layanan setelah seluruh pemeriksaan lulus.

## Contoh permintaan ke Cloud ML

Kedua endpoint menerima JSON. Contoh berikut memakai Bash dan server lokal.

### Cek harga rumah

```bash
curl -H 'Content-Type: application/json' http://127.0.0.1:8081/predict \
  -d '{"lokasi":"Depok","luas_m2":120,"jumlah_kamar":3,"jumlah_kamar_mandi":2}'
```

Keempat kolom pada contoh wajib diisi. Jika Anda melewatkan `luas_bangunan`, API memakai median luas bangunan dari metadata model. Model tidak memakai `usia_bangunan`.

Gunakan `estimasi_harga_rupiah` untuk perhitungan. API mengirim `rentang_bawah` dan `rentang_atas` sebagai teks dalam rupiah. Nilai `confidence` menunjukkan keyakinan model terhadap `kategori_harga`, terpisah dari rentang estimasi harga.

### Cari dari budget

```bash
curl -H 'Content-Type: application/json' http://127.0.0.1:8081/recommend-budget \
  -d '{"lokasi":"Bekasi","budget":500000000}'
```

Dengan lokasi dan anggaran saja, API mengembalikan `mode=rekomendasi` dan daftar `opsi`. Tambahkan setidaknya satu dari `luas_m2`, `luas_bangunan`, `jumlah_kamar`, atau `jumlah_kamar_mandi` untuk memperoleh satu `prediksi` dalam `mode=tepat`. API melengkapi detail kosong dengan median wilayah atau median global jika profil wilayah belum tersedia. Nilai `selisih` positif berarti harga perkiraan melebihi anggaran.

## Akun dan riwayat

Backend menggunakan JWT untuk akses dan mengganti refresh token setiap kali aplikasi memperbarui sesi. Pengguna dapat mengatur ulang sandi melalui email dan mengelola sesi perangkat lewat `/auth/sessions`.

- `GET /history`, `POST /history`, dan `DELETE /history/<id>` berlaku untuk akun yang sedang masuk.
- `POST /account/sync` menyinkronkan profil, draf, dan riwayat. Aplikasi dapat mengirim riwayat tanpa `usiaBangunan` dan `kondisi`.
- Admin dapat melihat statistik melalui `GET /stats` dan mengelola pengguna melalui `/api/users`. Panel memisahkan riwayat cek harga di `/admin/riwayat` dan riwayat anggaran di `/admin/riwayat?jenis=budget`.

## Data dan cara membaca hasil

Dari 64.650 baris CSV, [skrip seed](database/seed.py) menyaring 167 baris dengan luas tanah di bawah 10 m² atau harga di atas Rp100 juta per m². Setelah penyamaan nama lokasi, 64.483 baris tersisa mencakup 446 nama wilayah kanonik.

Formulir menyediakan 515 kabupaten dan kota. [Data cakupan](cloud_ml/model/cakupan_wilayah.json) mencatat contoh properti untuk 403 wilayah. Hanya 118 wilayah yang memiliki sedikitnya 100 contoh. Di bawah ambang itu, API mengirim `cukup_data=false` beserta `peringatan`, termasuk untuk wilayah tanpa contoh.

Rumah Point memakai dua model Random Forest. Model regresi memperkirakan harga dalam skala `log10`, lalu API mengubahnya kembali ke rupiah. Model klasifikasi mempelajari label berdasarkan median harga di kota yang sama. Harga di bawah median mendapat label **Murah**, sedangkan harga yang sama dengan atau di atas median mendapat label **Mahal**.

[Manifest pelatihan](cloud_ml/model/training_manifest.json) mencatat 51.586 baris latih dan 12.897 baris uji. Berikut [hasil evaluasi](ml/metrics.json) pada data uji tersebut.

| Ukuran | Hasil |
| --- | ---: |
| R² regresi | 0,5138 |
| Rata-rata selisih absolut harga (MAE) | Rp624.275.699 |
| Akurasi kategori Murah atau Mahal | 86,59% |

[Program pelatihan](ml/train.py) menghitung faktor rentang dari persentil ke-80 rasio galat pada data uji. API mengalikan estimasi dengan faktor bawah dan atas di `rentang_faktor`. [Metadata di Git](cloud_ml/model/meta.json) belum memuat kolom tersebut. Dengan berkas ini, API memakai rentang ±25%. Latih ulang model untuk menghasilkan metadata dengan faktor kalibrasi.

Lihat [sumber dan atribusi dataset](dataset/README.md) serta [dasar ambang cakupan](docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md). Halaman [dokumentasi model lokal](http://127.0.0.1:8080/dokumentasi) menampilkan perbandingan model, praproses, dan grafik dari [laporan statis](web/static/dokumentasi/).

## Pengujian

Jalankan pengujian Python dari akar repositori dengan lingkungan Python aktif. Perintah ini mencakup kelompok tes backend dan ML di CI.

```sh
python -m pytest database/test_auth.py web/test_auth_api.py cloud_ml/test_budget_api.py ml/test_train.py cloud_ml/test_predict.py -q
python database/migrate.py --verify
```

Untuk menguji aplikasi Flutter, mulai dari akar repositori.

```sh
cd mobile
flutter pub get
flutter analyze
flutter test
```

Untuk tes browser terpisah, pasang dependensi dengan `python -m pip install -r web/requirements-dev.txt` lalu jalankan `python -m pytest -m e2e web/e2e` dari akar repositori. Lihat [panduan deploy VPS](docs/DEPLOY-VPS.md) untuk konfigurasi server dan PM2.

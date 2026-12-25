# Rumah Point

Rumah Point adalah aplikasi Flutter untuk memperkirakan harga rumah di Indonesia. Pengguna mengisi spesifikasi rumah dan wilayah, lalu aplikasi meminta prediksi ke layanan cloud ML. Backend web menyimpan akun, riwayat prediksi, serta data latih untuk panel admin.

Proyek ini dibuat untuk PBL Teknik Informatika Polinema, Semester 5.

## Kondisi saat ini

Fitur utama sudah terpasang di branch `main`.

- Prediksi harga dan kategori `Murah` atau `Mahal` melalui `POST /predict`.
- Pencarian properti berdasarkan budget melalui `POST /recommend-budget`.
- Login, pendaftaran, verifikasi email, login Google, refresh token, logout, ganti sandi, lupa sandi, dan pengelolaan sesi.
- Riwayat prediksi per akun dengan cache lokal dan sinkronisasi ke server melalui `/account/sync`.
- Panel admin untuk dataset properti, riwayat, pengguna, model, kualitas data, visualisasi, dan pengaturan.
- Dokumentasi model di `/dokumentasi` yang membaca metrik dan visualisasi statis.
- Form wilayah Indonesia dengan 515 kabupaten atau kota dan penanda wilayah yang memiliki sedikitnya 100 baris data latih.
- Berbagi hasil prediksi dan menyimpan kartu hasil ke galeri pada platform yang mendukungnya.
- Build Android `1.0.1+3`.

Prediksi berjalan langsung dari aplikasi mobile ke cloud ML. Backend web tidak menjadi perantara prediksi.

## Arsitektur

```text
Flutter mobile -- POST /predict atau /recommend-budget --> Cloud ML (:8081)
Flutter mobile -- auth, riwayat, account sync ------------> Backend web (:8080)
Panel admin ------------------------------------------------> Backend web --> SQLite
Data SQLite ------------------------------------------------> ml/train.py --> artefak model
```

## Isi repositori

| Path | Isi |
| --- | --- |
| `mobile/` | Aplikasi Flutter untuk Android dan web |
| `cloud_ml/` | API Flask untuk prediksi dan rekomendasi budget |
| `web/` | Backend Flask, API auth dan riwayat, serta panel admin |
| `database/` | Migrasi, seed, auth, backup, dan `properti.db` |
| `ml/` | Training, metrik, cakupan wilayah, profil kota, dan manifest artefak |
| `dataset/` | Dataset union, skrip penyusunan, dan atribusi sumber |
| `docs/` | Rencana, panduan deploy, audit, dan catatan teknis |

File model `.joblib` berukuran besar dan tidak menjadi bagian dari checkout Git biasa. Deploy model memakai artefak hasil satu kali training yang cocok dengan `meta.json`, `cakupan_wilayah.json`, dan `profil_kota.json`.

## Prasyarat

- Python 3.12
- Flutter 3.47.2 dengan Dart yang kompatibel dengan `pubspec.lock`
- Android SDK jika ingin menjalankan aplikasi di perangkat Android
- Git

## Menyiapkan backend lokal

Jalankan perintah berikut dari akar repositori.

```bash
python -m venv .venv
# Windows PowerShell
.venv\Scripts\Activate.ps1
# Linux atau macOS
# source .venv/bin/activate

python -m pip install --upgrade pip
python -m pip install -r web/requirements.txt -r cloud_ml/requirements.txt pytest

python database/migrate.py
python database/auth.py bootstrap-admin
python database/migrate.py --verify
```

`.env.example` berisi nama variabel yang dibutuhkan. File tersebut tidak dimuat otomatis. Untuk pengembangan lokal tanpa SMTP, jalankan backend web dengan `RP_MAIL_MODE=console` agar kode verifikasi tercetak di terminal. Jangan memakai mode itu di VPS.

## Menyiapkan data dan model

`seed.py` mengisi ulang tabel `properti` dari dataset union. Data pengguna dan riwayat dipertahankan oleh skema migrasi, tetapi entri manual dari panel admin akan hilang ketika seed dijalankan ulang.

```bash
python database/seed.py
python ml/train.py
python ml/build_wilayah.py
python ml/build_profil_kota.py
python ml/manifest.py
python ml/manifest.py --cek
```

Jalankan layanan di terminal terpisah.

```bash
python cloud_ml/app.py
python web/app.py
```

Cloud ML memakai port `8081`. Backend web memakai port `8080`. Gunakan variabel `PORT` jika port tersebut sudah dipakai layanan lain.

## Menjalankan mobile

Mobile secara bawaan memakai layanan deploy berikut.

- Backend web: `https://rumahpoint.soraven.web.id`
- Cloud ML: `https://ml.soraven.web.id`

```bash
cd mobile
flutter pub get
flutter analyze
flutter test
flutter run
```

Untuk emulator Android dengan layanan lokal:

```bash
flutter run \
  --dart-define=API_URL=http://10.0.2.2:8080 \
  --dart-define=ML_URL=http://10.0.2.2:8081
```

Untuk perangkat fisik melalui USB, jalankan `adb reverse tcp:8080 tcp:8080` dan `adb reverse tcp:8081 tcp:8081`, lalu gunakan `API_URL=http://127.0.0.1:8080` dan `ML_URL=http://127.0.0.1:8081`.

Login Google di Android memerlukan `GOOGLE_SERVER_CLIENT_ID` yang berisi Web OAuth client ID.

```bash
flutter run --dart-define=GOOGLE_SERVER_CLIENT_ID=<web-oauth-client-id>
```

## Kontrak cloud ML

### `POST /predict`

Field wajib adalah `luas_m2`, `jumlah_kamar`, `jumlah_kamar_mandi`, dan `lokasi`. `luas_bangunan` boleh dikosongkan dan akan diisi memakai median dari metadata model.

`usia_bangunan` bukan fitur model dan tidak diperlukan oleh API cloud. Aplikasi mobile tetap dapat menyimpan kondisi bangunan sebagai informasi input pengguna, tetapi nilai tersebut tidak masuk ke pipeline model.

Contoh request:

```bash
curl -X POST http://127.0.0.1:8081/predict \\
  -H "Content-Type: application/json" \\
  -d '{"luas_m2":120,"luas_bangunan":63,"jumlah_kamar":3,"jumlah_kamar_mandi":2,"lokasi":"Depok"}'
```

Respons berisi estimasi rupiah, kategori harga, confidence, status cakupan wilayah, serta `rentang_bawah` dan `rentang_atas`. Rentang itu memakai faktor galat empiris pita 80 persen dari set uji model. API membatasi input pada rentang yang dianggap wajar agar prediksi tidak memakai spesifikasi yang jauh dari data latih.

### `POST /recommend-budget`

Field wajib adalah `budget` dan `lokasi`. API menerima `luas_m2`, `luas_bangunan`, `jumlah_kamar`, dan `jumlah_kamar_mandi` sebagai detail opsional. Tanpa detail, API mengembalikan hingga tiga pilihan. Dengan detail, API mengisi bagian yang kosong memakai profil median wilayah dan mengembalikan selisih terhadap budget.

### `GET /health`

Endpoint ini mengembalikan status kesiapan layanan cloud ML.

## Data dan model

Dataset union berisi 64.650 baris CSV. Setelah seed dan penyaringan data tidak wajar, 64.483 baris dipakai untuk training. Data tersebut mencakup 446 kota kanonik dan dipakai untuk membangun pilihan 515 kabupaten atau kota pada form mobile.

Model Random Forest memakai fitur `luas_m2`, `luas_bangunan`, `jumlah_kamar`, `jumlah_kamar_mandi`, dan `lokasi`. Harga dilatih dalam skala `log10`. `luas_bangunan` kosong diimputasi dengan median dari data training.

Hasil evaluasi training terbaru:

- Regresi Random Forest memiliki R² `0,5138`.
- MAE regresi sekitar `Rp624,3 juta` pada 12.897 baris uji bersih.
- Akurasi klasifikasi kategori `86,59%`.
- 118 wilayah memenuhi ambang cakupan aman, yaitu sedikitnya 100 baris data latih.

Metrik lengkap dan provenance artefak tersimpan di `ml/metrics.json` dan `cloud_ml/model/training_manifest.json`. Angka di halaman dokumentasi model dibaca dari berkas hasil perhitungan tersebut.

## Endpoint backend web

Backend web menyediakan rute publik, auth, riwayat, sinkronisasi akun, statistik, dan panel admin.

- Auth: `/auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout`, `/auth/verify-email`, `/auth/resend-code`, `/auth/forgot-password`, `/auth/reset-password`, `/auth/google`, `/auth/change-password`, dan `/auth/sessions`.
- Akun dan riwayat: `/account/sync`, `/history`, dan `/stats`.
- Admin: `/admin`, `/admin/properti`, `/admin/riwayat`, `/admin/pengguna`, `/admin/model`, `/admin/kualitas`, `/admin/visualisasi`, dan `/admin/pengaturan`.
- Dokumentasi model: `/dokumentasi` dan `/dokumentasi/perbandingan`.

Setelah deploy atau `git pull` di VPS, terapkan migrasi dan pastikan admin tersedia sebelum me-restart PM2.

```bash
python database/migrate.py
python database/auth.py bootstrap-admin
python database/migrate.py --verify
pm2 restart rumahpoint-web rumahpoint-cloud
```

## Pengujian

CI menjalankan Python 3.12, pytest backend dan cloud ML, verifikasi skema database, serta Flutter 3.47.2 dengan `flutter analyze` dan `flutter test`.

Perintah lokal:

```bash
python -m pytest -q
cd mobile
flutter analyze
flutter test
```

E2E Selenium berada di `web/requirements-dev.txt` dan tidak ikut dalam pytest default.

## Sumber data dan dokumentasi

Atribusi sumber dataset ada di `dataset/README.md`. Panduan deploy VPS ada di `docs/DEPLOY-VPS.md`. Rencana dan keputusan teknis ada di direktori `docs/`.


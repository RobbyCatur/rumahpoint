# Aktivasi Google Sign-In dan lupa kata sandi

Target panduan ini adalah aplikasi Android RumahPoint. Google Sign-In memakai
Google OAuth, sedangkan kode verifikasi dan reset kata sandi dikirim melalui SMTP.
Keduanya dikonfigurasi terpisah.

## 1. Siapkan Google OAuth

1. Buka [Google Cloud Console](https://console.cloud.google.com/) dan pilih atau buat
   project RumahPoint.
2. Buka **Google Auth Platform → Branding**. Isi nama aplikasi, email dukungan,
   dan email kontak. Pada **Audience**, gunakan **External** bila pengguna memakai
   akun Gmail di luar organisasi. Tambahkan akun penguji di **Test users** selama
   konfigurasi pengujian.
3. Pada **Data Access**, cukup gunakan identitas dasar: `openid`, `email`, dan
   `profile`. Alur login ini tidak memerlukan akses kotak masuk Gmail.
4. Buka **Clients → Create client → Web application**. Beri nama
   `RumahPoint Backend`, lalu simpan **Client ID** berakhiran
   `.apps.googleusercontent.com`. Ini yang dipakai sebagai `GOOGLE_CLIENT_ID`
   pada server dan `GOOGLE_SERVER_CLIENT_ID` saat build Android. Alur Android
   saat ini menyerahkan ID token langsung ke backend, sehingga tidak memakai
   callback redirect OAuth milik aplikasi web.
5. Buat client kedua dengan jenis **Android**. Isi package name
   `rumahpoint.soraven.web.id` dan SHA-1 sertifikat yang menandatangani APK.
   Kedua client harus berada pada project Google Cloud yang sama.

Ambil SHA-1 dari keystore debug pada mesin yang dipakai untuk build:

```powershell
& 'D:\new\Android Studio\jbr\bin\keytool.exe' -list -v `
  -keystore "$env:USERPROFILE\.android\debug.keystore" `
  -alias androiddebugkey -storepass android -keypass android
```

`mobile/android/app/build.gradle.kts` saat ini memakai signing config debug
untuk debug maupun release. Saat signing key berubah, atau APK ditandatangani
ulang oleh Google Play, daftarkan SHA-1 sertifikat yang baru.

Referensi: [konfigurasi OAuth](https://developers.google.com/workspace/guides/configure-oauth-consent),
[pembuatan client](https://developers.google.com/workspace/guides/create-credentials),
dan [konfigurasi plugin Google Sign-In Android](https://pub.dev/packages/google_sign_in_android).

## 2. Siapkan pengirim email

Siapkan `SMTP_HOST`, `SMTP_PORT`, `SMTP_USER`, `SMTP_PASSWORD`, dan `MAIL_FROM`
dari penyedia email. `MAIL_FROM` harus memakai pengirim yang diizinkan penyedia.
Jika memakai domain sendiri, selesaikan verifikasi domain dan DNS SPF/DKIM
sesuai instruksi penyedia.

Untuk uji menggunakan Gmail:

1. Pakai akun Gmail pengirim milik tim.
2. Aktifkan **2-Step Verification**.
3. Buat App Password di [Google App Passwords](https://myaccount.google.com/apppasswords).
   Masukkan App Password pada `SMTP_PASSWORD`.
4. Gunakan `smtp.gmail.com`, port `587`, dan alamat Gmail lengkap untuk
   `SMTP_USER` serta alamat pengirim pada `MAIL_FROM`.

App Password hanya tersedia pada akun yang memenuhi syarat; kebijakan akun
organisasi atau Advanced Protection dapat membatasi fitur ini.
Referensi: [App Passwords](https://support.google.com/accounts/answer/185833?hl=en)
dan [pengaturan SMTP Google](https://support.google.com/a/answer/176600?hl=en).

## 3. Masukkan konfigurasi di VPS

Tambahkan kunci berikut ke objek `env` aplikasi **rumahpoint-web** pada
`/opt/rumahpoint/ecosystem.config.js`, sambil mempertahankan konfigurasi yang ada:

```javascript
GOOGLE_CLIENT_ID: "CLIENT_ID_WEB.apps.googleusercontent.com",
RP_MAIL_MODE: "smtp",
SMTP_HOST: "smtp.gmail.com",
SMTP_PORT: "587",
SMTP_USER: "email-pengirim@gmail.com",
SMTP_PASSWORD: "APP_PASSWORD_PENGIRIM",
MAIL_FROM: "RumahPoint <email-pengirim@gmail.com>",
```

Jika menggunakan penyedia SMTP lain, ganti contoh Gmail dengan data penyedia.
Simpan password langsung di VPS. Mengedit `.env` saja tidak memperbarui
konfigurasi PM2 pada setup ini; gunakan `env` di ecosystem config.

Backend web juga harus diperbarui ke kode fitur Google/email. Sebelum pembaruan
repo, cadangkan database produksi dan periksa perubahan lokal VPS. Pada
9 Desember 2026, hanya dua berkas layanan ML yang diperbarui untuk perbaikan
budget; langkah `git pull` tanpa penanganan diff/database belum cukup aman.
Lihat [catatan deploy](DEPLOY-VPS.md#memperbarui-fitur-budget).

Setelah kode web terbaru terpasang, jalankan di VPS:

```bash
cd /opt/rumahpoint
.venv/bin/python -m pip install -r web/requirements.txt
.venv/bin/python -c 'from google.auth.transport.requests import Request; from google.oauth2.id_token import verify_oauth2_token'
.venv/bin/python database/migrate.py
pm2 restart ecosystem.config.js --only rumahpoint-web --update-env
pm2 save
```

Migrasi 012 menambahkan kode email dan identitas Google. Akun lama ditandai
terverifikasi dari waktu pembuatannya sehingga tetap bisa masuk.

## 4. Build dan uji Android

Client ID yang dipakai build harus sama dengan Web Client ID pada server:

```powershell
cd mobile
flutter build apk --dart-define=GOOGLE_SERVER_CLIENT_ID=CLIENT_ID_WEB.apps.googleusercontent.com
```

Pasang hasil build, lalu periksa:

1. **Google:** pilih akun Google penguji, pastikan aplikasi membuka Beranda.
2. **Pendaftaran email:** daftar dengan email yang dapat diakses, terima kode,
   lalu selesaikan verifikasi.
3. **Lupa kata sandi:** gunakan akun aktif dengan email terverifikasi, minta kode,
   masukkan kode 6 digit, lalu simpan kata sandi baru minimal 8 karakter.
   Pastikan dapat masuk dengan kata sandi baru dan kata sandi lama ditolak.

Kode berlaku 10 menit dan hanya dapat digunakan sekali. Reset kata sandi
mencabut sesi perangkat yang sudah ada. Respons permintaan reset sengaja
generik; HTTP 200 saja belum membuktikan email sudah sampai, jadi periksa inbox
atau spam saat uji.

Jika endpoint membalas 404, kode backend fitur ini belum terpasang. Jika dialog
Google gagal setelah memilih akun, periksa package, SHA-1, dan Web Client ID.
Jika kode email tidak diterima, periksa konfigurasi SMTP serta log pengiriman
`rumahpoint-web` tanpa menampilkan kode atau password ke log.

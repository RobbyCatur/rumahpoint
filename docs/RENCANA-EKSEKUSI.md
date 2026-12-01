# RENCANA EKSEKUSI — Rumah Point
Dokumen kerja siap-eksekusi (melengkapi `Proposal-RumahPoint.md`). Fokus: **login JWT hybrid + riwayat per-user + admin + dataset multi-kota**.

## 0. Status terkini (diperbarui Okt 2026)
- ✅ **Fase 0 konektivitas**: `AndroidManifest` (`usesCleartextTraffic`+INTERNET) & **CORS** cloud — SELESAI.
- ✅ **Fase 1 dataset (Rute B → ekspansi nasional Rute C+A)**: union di DB **64.650 baris / 595 nama
  lokasi** (= **403** kabupaten/kota resmi setelah nama dipetakan) dari 99.co (214 kota, scraper
  sendiri, indeks habis) + rumah123 (selesai 331/331) + FLUS Kaggle CC0 (komersil saja) + sumber lama.
  **Keputusan dosen: "masukkan seluruh kota, data apa adanya"** — kualitas dibuka ke user, TIDAK
  dipangkas. Bentuk pemberitahuan ke penggunanya **diganti 21 Okt 2026**: bukan lagi "tier 5 level" (T1 n≥150 …
  T5 n<10) tapi **2 tingkat** — `cukup_data` (`n≥100`) + satu kalimat peringatan — dengan dasar kurva
  belajar, lihat `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md`.
- ✅ **Skema & migrasi**: `cities` (581 lokasi + provinsi via `006_all_cities.sql`), `schema_version`, gerbang `verify` lolos. Backup pra-integrasi: `properti.db.bak-pre-integrasi-20261015`.
- ✅ **Model ter-retrain nasional**: RF **R²=0,4915**, klasifikasi **akurasi 0,8647**, MAE rupiah
  Rp 1,83 M ≈ galat khas **1,45×** (turun dari 0,828/0,933 @peta 7 kota — konsekuensi wajar "apa
  adanya"; per-kota di `ml/metrics.json:regression_by_city`). Cakupan: **118 dari 515** kabupaten/kota
  berdata ≥100 baris.
- ✅ **Fase 4 cloud**: `/predict` + CORS + `cukup_data`/`peringatan`; teruji lewat HTTP, termasuk uji
  silang 515 entitas: bendera di form dan jawaban API **sepakat 515/515** (sumber angka:
  `cloud_ml/model/cakupan_wilayah.json`, dihasilkan `python ml/build_wilayah.py`).
- ✅ **Fase QA dasar**: `flutter analyze` (bersih) + `flutter test` (lulus). **Uji on-device `adb reverse` DILEWATI** (adb tidak tersedia di PATH) — lihat langkah di bawah.
- 🆕 **Arahan dosen 29 Okt 2026 — dokumentasi model di web** (belum dibangun): halaman **read-only**
  berisi alasan pemilihan RF + perbandingan dengan model lain (boleh dari jobsheet), jejak praproses,
  dan visualisasi. Batas tegas: **web tidak melatih atau memproses apa pun**. Rencana + fakta VPS
  terverifikasi ada di `docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md`. Prakondisi: ~~kode cloud di VPS
  tertinggal~~ → **sudah dideploy 29 Okt 2026** (`/predict` kini membalas `cukup_data` + `peringatan`,
  `cakupan_wilayah.json` ikut terpasang; prosedur di `docs/DEPLOY-VPS.md` §7). Per 29 Okt server sudah
  di-`pull` bersih ke **`6747cd7`** (PR #9) dan joblib keluar dari index git (`121bf48`).
- 🔜 **MASIH DIKERJAKAN (desain final, sesuai §4 proposal)**: Fase 2 (auth/history/admin) & Fase 3
  (layar Login/Register mobile). Riwayat untuk saat ini masih **LOKAL**. Dropdown wilayah mobile
  **sudah** pakai aset 34 provinsi → 515 kab/kota (+GPS); yang belum hanyalah versi server-nya
  (`/cities`) dan penyatuan nama dengan DB. (Batch rumah123 + rantai ulang data SUDAH tuntas 16 Okt.)

## 1. Urutan kerja (bertahap)
> **Catatan penamaan**: seluruh dokumen & kode memakai **nama kolom bahasa Indonesia** milik skema berjalan (`lokasi, luas_m2, jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, harga, kategori_harga`). Jangan pakai sinonim Inggris agar tidak membingungkan.

**Fase 0 — Pra-eksekusi (blocking)**
1. Konfirmasi ulang ke dosen: kini ada **login** (membatalkan "tanpa login"). 
2. Perbaikan konektivitas: `AndroidManifest` (`usesCleartextTraffic` + INTERNET), `adb reverse` :8081 & :8080; `--dart-define ML_URL/API_URL`.

**Fase 1 — Dataset multi-kota (Rute B)**
1. Kumpulkan CSV per-kota; **petakan tiap sumber ke skema seragam** `properti`: `lokasi, luas_m2, jumlah_kamar, jumlah_kamar_mandi, usia_bangunan, harga` (kolom yang tak ada di suatu sumber → `NULL`).
2. Normalisasi nama kota (mis. "Jak. Utara"→"Jakarta Utara"); tambah kolom `sumber` (asal dataset) untuk atribusi; opsional `luas_bangunan` bila sumber punya (mis. Surabaya) — diperlakukan sebagai fitur tambahan yang mungkin kosong.
3. Turunkan `kategori_harga` dari ambang (mis. Rp 2 M) bila tidak tersedia.
4. Simpan CSV gabungan di `dataset/properti_multi_kota.csv` + perbarui `dataset/README.md` (sumber, pemetaan kolom, lisensi).
5. Perbarui `database/seed.py` → baca CSV gabungan → isi tabel `properti` (kolom `sumber`/`luas_bangunan` ditambahkan via migrasi).
6. `ml/train.py`: encoding `lokasi` (one-hot untuk kota ber-data cukup + target/frequency untuk sisanya); retrain; `metrics.json` + **evaluasi per-region**.

**Fase 2 — Backend (auth + history + admin) — satu-satunya pemegang DB**
1. Skema DB baru (lihat §3). 
2. Endpoint auth JWT hybrid (lihat §4): register/login/refresh/logout.
3. Endpoint riwayat (per-user, butuh access).
4. Panel admin (CRUD `properti` + `/stats`), khusus role admin.
5. Guard: `role`, `is_active`, revocation (reuse-detector).

**Fase 3 — Mobile**
1. Layar **Login**, **Register**.
2. Interceptor `dio`: sisip access token; 401 → `/auth/refresh` sekali → retry; gagal → ke Login.
3. Simpan refresh di `flutter_secure_storage`; cache riwayat di `shared_preferences` (offline).
4. Layar Hasil + tombol "Simpan ke riwayat"; layar Riwayat (server + cache).

**Fase 4 — Cloud**: tetap `/predict` tanpa DB; aktifkan **CORS** (uji Chrome). (opsional: validasi access token bila ingin proteksi — tidak wajib.)

**Fase 5 — QA (A3)**: ≥15–20 test case (≥8 auth/riwayat/admin); `flutter analyze`+`test`; laporan QA.

**Fase 6 — Integrasi & demo**: `adb reverse` dua port; alur end-to-end user + admin.

**Fase 7 — Dokumentasi model di web (arahan dosen, 29 Okt 2026)** — rincian:
`docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md`
1. `ml/perbandingan.py` → `ml/perbandingan_model.json`: kandidat dari jobsheet (LinearRegression, SVR,
   KNN, GaussianNB, SVC) + DecisionTree + HistGradientBoosting + garis bawah mayoritas. Split sama
   dengan `train.py`; **tidak menulis ke `cloud_ml/model/`**.
2. `ml/laporan.py` → `web/static/dokumentasi/*.svg` + `dokumentasi.json`: jejak praproses 8 langkah,
   8 grafik, provenance (hash + versi + mesin). Angka dihitung, bukan diketik.
3. Rute `/dokumentasi` **read-only**; `web/requirements.txt` tetap `flask` + `flask-cors`.
4. Deploy kode cloud terbaru + `cakupan_wilayah.json`, lalu unggah artefak dokumentasi.

## 2. Arsitektur final
```
Mobile --POST /predict (no DB)--> Cloud ML
Mobile --auth + riwayat--> Backend Web (Flask+SQLite+JWT)
Admin(web) --CRUD + statistik--> Backend Web --> SQLite --train.py--> model --> Cloud
```

## 3. Skema DB (SQLite)
Tabel `properti` **yang sudah ada dipertahankan**; migrasi berjalan menambah `sumber` dan `luas_bangunan` (opsional). Pada fase ekspansi nasional yang sudah disetujui, tambahkan `provinsi TEXT NULL` melalui `ALTER TABLE`, backfill tujuh kota memakai mapping statis yang direview, lalu seed ulang dan uji rollback sebelum form provinsi→kota diaktifkan. Tabel baru: `users`, `refresh_tokens`, `history`.
```
properti(id PK, id_properti, provinsi TEXT NULL, lokasi, luas_m2, jumlah_kamar,
         jumlah_kamar_mandi, usia_bangunan, harga, kategori_harga,
         sumber TEXT, luas_bangunan REAL NULL)        -- kolom lama tetap; `provinsi` untuk ekspansi nasional
users(id PK, username, email UNIQUE, password_hash, role 'user'|'admin', is_active, created_at)
refresh_tokens(id PK, user_id FK, token_hash, family_id, user_agent, ip_hint,
               expires_at, revoked_at NULL, created_at)
history(id PK, user_id FK, lokasi, luas_m2, jumlah_kamar, jumlah_kamar_mandi,
        usia_bangunan, estimasi_harga REAL, kategori_harga, confidence REAL, created_at)
```
Fitur model tetap: numerik `luas_m2, jumlah_kamar, jumlah_kamar_mandi, usia_bangunan` (+ `luas_bangunan` bila dipakai), kategorikal `lokasi`.

## 4. Kontrak API (Backend Web)
**Auth**
- `POST /auth/register {username,email,password}` → 201 `{access, refresh, user}`
- `POST /auth/login {email,password}` → 200 `{access, refresh, user}` | 401 salah
- `POST /auth/refresh {refresh_token}` → 200 `{access, refresh}` (rotasi) | 401 (revoked/expired/reuse→cabut family)
- `POST /auth/logout {refresh_token}` → 204 (revoke)

**Riwayat (Bearer access)**
- `GET /history` → list milik user
- `POST /history {…fitur, estimasi_harga, kategori_harga, confidence}` → 201
- `DELETE /history/<id>` → milik user saja

**Admin (Bearer access + role=admin)**
- `POST/PUT/DELETE /properti…` (CRUD)
- `GET /stats` → agregat (jumlah prediksi, sebaran kota, kategori)
- `GET /api/properti` (list)

## 5. Auth spec (JWT hybrid)
- Access: JWT HS256, **TTL 15 mnt**, klaim `sub=user_id`, `role`, `exp`. Secret via **env** `JWT_SECRET`.
- Refresh: opaque 256-bit, **TTL 7 hari**, disimpan **SHA-256 hash** di `refresh_tokens`, `family_id` per sesi perangkat.
- Rotasi + **reuse detection** → cabut seluruh family saat token revoked lama dipakai.
- Device binding: `user_agent`+fingerprint; **IP = sinyal lunak** (bukan revoke keras).
- Admin disable `is_active=0` → refresh diblokir, access mati ≤ TTL.
- Pustaka: `PyJWT`/`Flask-JWT-Extended`, hash password `werkzeug.security`/`bcrypt`.

## 6. Dataset union dan ekspansi nasional (Rute B → A/C) — SUDAH DIEKSEKUSI (Okt 2026)
- **Keputusan dosen (final)**: "masukkan seluruh kota yang ada di Indonesia dengan data apa adanya" → tidak ada floor minimum; kualitas dibuka ke user. ~~disclosed via tier 5 level~~ → **diganti 21 Okt 2026** menjadi **2 tingkat** yang bisa dipertanggungjawabkan: `cukup_data` bila **n≥100**, selain itu satu kalimat peringatan ("Model belum punya cukup data untuk wilayah ini — estimasi bisa kurang akurat"). Garis 100 diambil dari eksperimen **kurva belajar**, bukan dari angka lama 150 yang sebenarnya target pengumpulan data. Rinci + bukti: `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §3 dan §5. Ini **membatalkan** decision gate lama ("tidak ada scraper sebelum persetujuan") — Rute C disetujui tim+dosen Okt 2026.
- **Sumber aktif di union** (rinci + baris per sumber: `dataset/README.md`): uas-properti 6 kota · scraper 99.co sendiri **214 kota** (indeks habis) · scraper rumah123 sendiri (sitemap SRP resmi + JSON; 331 kab/kota, **211 berjalan**) · FLUS Kaggle CC0 `zororaka/indonesia-affordable-housing` (hanya `subsidy_status=komersil`; subsidi direncanakan jadi JSON acuan, belum dibangun) · ColectDataRumah/east_surabaya lama.
- **Hasil**: union di DB **64.650 baris / 595 nama lokasi** (cap 2000/kota; CSV
  `properti_multi_kota.csv` sudah menyamai DB: 64.650 baris / 595 lokasi — angka 64.323/572 yang
  disebut di lama adalah tahap sebelum batch susulan) + filter NON_ID (entri internasional sitemap
  rumah123) + **REMAP dua lorong** nama non-administratif. Metrik terkini: **R² 0,4915 / akurasi
  0,8647** (turun vs peta 7 kota — konsekuensi "apa adanya"; per-kota di `metrics.json`). Cakupan:
  **403** entitas `wilayah.json` terpetakan ke data latih, **118** di antaranya n≥100. Periksa-cakupan
  lama: `dataset/cakupan_514.csv` isinya **515 baris = 399 berdata + 116 NOL** (versi awal yang
  "376/139/26 kembar" sudah tertimpa).
- **Aturan scraping (wajib dipertahankan)**: comply `robots.txt`, delay ≥4s + jitter, tanpa endpoint API/ajax, tanpa login/CAPTCHA-bypass, retry backoff; atribusi + ToS dicatat di `dataset/README.md`.
- **Wilayah dan migrasi**: `provinsi` tersedia via tabel `cities` + `006_all_cities.sql` (bukan kolom `properti` — join `city_id`). `kategori_harga` tetap diturunkan dari median harga **per nama lokasi**.
- **Provenance dan kualitas**: batch scrape tercatat di `raw_sources/` (sumber=nama portal/kota) + log batch rumah123 dengan label tier. Audit: `migrate.py --verify`.
- **Sisa pekerjaan ekspansi**: dropdown kota mobile + endpoint `/cities` (tabel `cities` sudah 581 lokasi); penutupan **112 entitas nol** — terukur 22 Okt dari `cloud_ml/model/cakupan_wilayah.json` (515 entitas `wilayah.json` − 403 yang punya baris); angka 139 yang disebut di lama berasal dari peta 376-entitas sebelum batch rumah123 tuntas (cek FLUS subsidi → uji slug luar-sitemap rumah123 → portal Pinhome); deduplikasi lintas portal; evaluasi per-provinsi.
- **Kualitas baris (22 Okt)**: `ml/train.py:load_and_clean` kini **menyaring 167 baris mustahil**
  (`harga/luas_m2 > 1e8` ATAU `luas_m2 < 10`) sebelum melatih — lihat §12 dokumen diskusi. Selama
  baris itu masih ada di `properti.db`, ia tetap masuk ke **set uji** dan menyeret MAE rupiah ke
  Rp 1,83 M; setelah DB dibersihkan, MAE yang dilaporkan jadi ±Rp 0,62 M. Ganti angka itu di
  FAQ/Disclaimer/landing (`web/app.py:136-138`) **bersamaan** dengan training ulang, jangan sebelum.

## 7. Perubahan dependensi
- Mobile pubspec: tambah `flutter_secure_storage`, pertahankan `dio` (tambah interceptor), `flutter_riverpod`, `go_router`, `shared_preferences`. Fitur bagikan hasil menambah `share_plus` (share sheet sistem) + `gal` (simpan galeri); `path_provider` tidak ditambahkan karena `share_plus` sudah menulis berkas sementara sendiri.
- Backend requirements: `flask`, `flask-cors`, `PyJWT`/`flask-jwt-extended`, `werkzeug`/`bcrypt`.

## 8. Definisi selesai (per fase)
- F1: `dataset/properti_multi_kota.csv` + seed + metrics per-region terisi.
- F2: register/login/refresh/logout + history + admin lolos uji API manual.
- F3: flutter analyze+test lulus; alur login→simpan→riwayat jalan di emulator/device (adb reverse).
- F5: ≥15 test case terdokumentasi; laporan QA.
- F7: `/dokumentasi` tampil **tanpa mengimpor pustaka ML**; angka di `dokumentasi.json` = `metrics.json`
  (dicek otomatis); hash yang ditampilkan = hash berkas di server; tidak ada rute web yang memicu pelatihan.

## 9. Risiko & mitigasi
- Data antar-kota tidak merata → evaluasi per-region, jangan klaim akurasi global.
- Refresh revoke/rotasi bug → uji reuse detection eksplisit.
- HTTP cleartext di Android → `usesCleartextTraffic`/tunnel HTTPS; jangan hard-bind IP.
- Dosen menolak on-cloud/ login → fallback: riwayat lokal-per-perangkat; catat sebagai deviasi.

## 10. Notulen keputusan (user)
- Dataset: **Rute B dulu → A/C**; target **semua kota tersedia**.
- Auth: **JWT hybrid full** (rotasi + reuse + device bound), **TTL access 15 mnt / refresh 7 hari** (final: 7 **hari**, bukan 7 jam — supaya user tak login ulang tiap hari).
- Riwayat: **server-authoritative + cache offline**.
- **Admin role** via web (login role admin).

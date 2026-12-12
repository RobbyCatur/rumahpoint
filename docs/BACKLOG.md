# BACKLOG — Rumah Point
Daftar pekerjaan untuk dibagi ke Trello (1 kategori = 1 list, 1 item = 1 kartu).
Item yang **sudah selesai** tidak dimasukkan (union dataset, training, CRUD web dasar, AndroidManifest).

**Legenda**: **[S/M/L]** = estimasi kecil/sedang/besar · **(kritis)** = jalur kritis yang memblokir pekerjaan lain.

---

## 1. Mobile

- [x] ~~**[L] Struktur 3 tab (Home/Riwayat/Profile)**~~ **SELESAI** — `StatefulShellRoute` di `lib/router.dart` + `main_shell.dart`: `/beranda` (sapaan + CTA gulir ke form), `/riwayat`, `/profil`, `/` **onboarding**, `/login`, `/forgot-password`, `/hasil`. **Catatan: `GoRouter` tidak punya `redirect`** — semua rute terbuka tanpa login, jadi kartu "Login wajib untuk semua fitur" di §4 belum berupa perlakuan
- [x] ~~**[M] Layar Login & Register**~~ **SELESAI** — UI + validasi + panggil `/auth/register|login` + error generik; sesi disimpan di `flutter_secure_storage`, dipulihkan via `/auth/refresh`.
- [x] ~~**[M] (kritis) Token & auto-refresh**~~ **SELESAI (PR #34)** — interceptor di `authenticated_api.dart`: 401 → refresh → retry → gagal ke Login; sesi disimpan di `flutter_secure_storage`
- [x] ~~**[S] Home: sapaan + CTA "Analisis Harga Rumah"**~~ **SELESAI** (`home_screen.dart` ±800 baris)
- [ ] **[S] Home: kartu "Analisis Terakhir" + ringkasan mini + daftar kota didukung**
- [ ] **[S] Form: field opsional harga penawaran penjual (`harga_diminta`)** — **belum ada di mana pun**: dicek 22 Okt, kata itu tidak muncul di `mobile/lib`, `cloud_ml/app.py`, maupun `web/app.py`
- [x] ~~**[M] Form: dropdown provinsi → kota (cascading)**~~ **SELESAI via aset** — `wilayah_service.dart` + `wilayah_field.dart` (bottom sheet provinsi→kab/kota, pencarian, 5 item terlihat); ~~"menunggu skema `provinsi`"~~ sudah terjawab `cities` + `006_all_cities.sql`
- [x] ~~**[M] Form: deteksi kota otomatis via GPS**~~ **SELESAI, dan lebih baik dari teks kartu ini** — `LocationService.currentPosition()` (akurasi `low`, batas 10 dtk, izin ditolak → `null` → user pilih manual), lalu `WilayahService.locate()`: **uji titik GPS di dalam poligon batas kab/kota** (`assets/data/batas.json`, ±2,1 MB, kalau lebih dari satu poligon memuat yang terkecil dipilih = kota otonom di dalam kabupaten induknya) → **fallback ke centroid terdekat** (`nearest`, Euclidean). Yang **tidak** ada: batas radius ±30 km dan default "Jakarta Selatan" — jadi GPS selalu mengisi wilayah, bukan hanya saat dekat. Kalau radius itu masih diinginkan, itu pekerjaan baru.
- [ ] **[S] (reproduktibilitas) Generator `batas.json` belum masuk repo** — asetnya ter-commit dan ikut terkemas di APK (`pubspec.yaml:78`), tetapi pembangkitnya `tools/build_batas.js` + `tools/fix_pusat.js` berstatus **belum ter-`git add`** (dan **lisensinya masih dua versi**: situs geoBoundaries menulis **CC BY 4.0**, komentar di skrip menulis "ODCL" — belum didamaikan, padahal keduanya menuntut atribusi). Akibatnya tidak ada seorang pun di tim yang bisa membangun ulang aset itu. Perlu: commit `tools/` + damaikan catatan lisensi (sudah ditulis sebagai pekerjaan di `dataset/README.md` §Aset non-data) + sebut `batas.json` di `AGENTS.md`/`README.md` (dokumen sekarang hanya menyebut `wilayah.json`)
- [x] ~~**[S] GPS: privasi & manifest**~~ **SELESAI dengan satu deviasi** — `AndroidManifest.xml` memakai **`ACCESS_COARSE_LOCATION`** (bukan `ACCESS_FINE_LOCATION` seperti teks kartu ini) karena akurasi level kab/kota memang cukup; `INTERNET` + `usesCleartextTraffic=true` ✓. Koordinat tidak pernah dikirim ke cloud (hanya nama wilayah). **Catatan terpisah**: teks `privacy_screen.dart:86` yang menyatakan "Data prediksi Anda digunakan untuk meningkatkan akurasi model" itu **belum benar** — riwayat masih lokal dan tidak ada saluran umpan balik ke data latih. → **SEJAK PR #34/10 Des 2026**: teks privacy sudah dirombak (`privacy_screen.dart:31` kini menulis "Model dilatih dari dataset properti yang dikelola tim", tidak lagi mengklaim riwayat user dipakai melatih) dan riwayat prediksi kini **tersimpan ke server** lewat `POST /history` (masih belum di-umpan-balik ke data latih — klaim soal latih tetap tidak dibuat).
- [ ] **[S] (kritis) Hasil: kartu perbandingan** — selisih Rp & %, verdict, keterangan + rentang ±25% + disclaimer galat model
- [ ] **[S] Hasil: bedakan label kategori ("Posisi di pasar {kota}") vs verdict perbandingan**
- [ ] **[S] Hasil: perluas rekomendasi rule-based sesuai arah selisih**
- [x] ~~**[M] Simpan hasil ke riwayat server + fallback lokal saat offline**~~ **SELESAI (PR #34, 10 Des 2026)** — sisi lokal sudah jalan; sisi server kini tersambung via `POST /history` (+ interceptor auto-refresh). Riwayat prediksi tersimpan ke server dan tampil di panel admin `/admin/riwayat`.
- [x] ~~**[L] (kritis) Riwayat: sinkron server + cache offline**~~ **SELESAI (PR #34, 10 Des 2026)** — cache lokal (`shared_preferences`) + sinkron server (`POST /history`, `web/account_sync.py`) sudah ada; DB VPS memuat riwayat prediksi nyata.
- [x] ~~**[M] Riwayat: filter (tanggal, kota, verdict, rentang harga) + urut + grouping per bulan + cari kota**~~ **SELESAI kecuali satu** (`history_screen.dart` ±404 baris): filter **kategori**, **bulan**, **lokasi** (dropdown kota unik dari riwayat) + **cari** teks + **grouping per bulan** ✓. **Tidak ada filter rentang harga** — kalau masih diinginkan, itu kartu baru.
- [ ] **[M] Riwayat: aksi item** — tap detail ✓, "Analisis ulang" (prefill form), swipe hapus + konfirmasi, dan ~~bagikan teks~~ → **bagikan gambar SELESAI** (kartu hasil ditangkap jadi PNG: tombol di `/hasil` + ikon di tiap kartu riwayat, `share_result_sheet.dart`). Yang ada sekarang hanya **hapus semua** (dengan konfirmasi) di level halaman
- [x] ~~**[S] Riwayat: empty state + CTA ke form**~~ **SELESAI** — state "Belum ada riwayat" ada (`history_screen.dart:389`)
- [x] ~~**[M] Profile: preview card (foto, nama, email disamarkan) → halaman info pribadi**~~ **SELESAI** — `profile_screen.dart` → `personal_info_screen.dart` (ringkasan + form nama/email)
- [x] ~~**[M] Profile: Akun & Keamanan**~~ **SELESAI (backend 29 Nov 2026)** — ganti sandi (`/auth/change-password`), daftar & cabut sesi/perangkat (`/auth/sessions`), dan reset sandi lewat email (`/auth/forgot-password|reset-password`) sudah terpasang di backend. **Yang masih bisa jadi kartu baru**: UI mobile untuk daftar sesi & cabut perangkat belum dihadirkan di layar.
- [ ] **[M] Profile: Privasi & Data** — hapus semua riwayat, unduh data saya. **Hapus riwayat lokal ✓** (`Hapus Riwayat` di `history_screen.dart`); unduh data saya belum
- [x] ~~**[M] Profile: halaman statis** — Preferensi (tema/bahasa), Bantuan/FAQ, Legal, Tentang~~ **SELESAI untuk tema + bantuan + legal** — `settings_screen.dart` (Mode Gelap), `help_regulation_screen.dart` (FAQ, Laporkan Masalah, Hubungi Kami, Syarat & Ketentuan, Kebijakan Privasi, Disclaimer). **Yang tersisa**: pilihan **bahasa** dan halaman **Tentang** (versi/tim/attribution dataset)
- [x] ~~**[S] Profile: Logout**~~ **SELESAI** — tombol "Keluar dari Akun" (`profile_screen.dart:248`). **Opsional "hapus akun" belum**
- [x] ~~**[S] `flutter analyze` + widget test tetap hijau**~~ **TERUS JALAN** — terkunci di test: `wilayah_service_test.dart` mengunci angka **118 wilayah didukung**; kalau training berikutnya menggeser angka, jalankan `python ml/build_wilayah.py` lalu sesuaikan test-nya (bukan dianggap regresi)
- [ ] **[S] Teks Pengaturan menyesatkan** — `settings_screen.dart:55` menulis _"Gunakan cache SQLite (Mode Offline)"_, padahal riwayat disimpan lewat **`shared_preferences`** dan tidak ada SQLite di sisi gawai. Pilih: betulkan teksnya, atau memang implementasikan SQLite. Jangan biarkan UI mengklaim mesin yang tidak ada
- [x] ~~**[S] Teks Kebijakan Privasi belum benar**~~ **SELESAI (redesign PR #33, 10 Des 2026)** — `privacy_screen.dart` sudah dirombak; teks kini menulis "Model dilatih dari dataset properti yang dikelola tim" (baris 31), tidak lagi mengklaim "Data prediksi Anda digunakan untuk meningkatkan akurasi model". Klaim yang dulu salah itu sudah hilang.

## 2. Web — Landing

- [x] ~~**[L] Landing page statis** — hero, cara kerja, fitur, screenshot, kartu metrik model, FAQ, footer (tanpa login/form)~~ **SELESAI** — `web/app.py` `/`: hero, blok "Cara Kerja", kartu statistik (403 kab/kota · 64.650 data latih · R² 0,49 · 86,5 %), FAQ, footer + tautan "Login Admin". **Tanpa screenshot** (tidak ada berkas gambar di repo) — kalau tetap diinginkan, itu kartu baru
- [ ] **[S] Tombol: Unduh APK + Panduan Pengguna** (+ tautan opsional video/kontak) + link kecil "Login Admin" — jangkar `#unduh` dan tombolnya **sudah ada**, tapi isinya masih `"APK Rumah Point — segera tersedia"` dan **file `.apk` belum pernah dibangun**; halaman **Panduan Pengguna belum ada** (tidak ada route `/panduan`/`/guide`). "Login Admin" ✓
- [ ] **[M] Halaman Panduan Pengguna (user guide)**
- [ ] **[S] Build & hosting file APK** untuk diunduh

## 3. Web — Panel Admin

- [x] ~~**[S] Halaman `/admin/login`**~~ **SELESAI** — sejak 29 Nov 2026 autentikasi ke tabel `users` (`role='admin'`, `is_active=1`), bukan lagi satu password bersama. **"Tolak akun non-admin"** ✓ terimplementasi; guard admin menerima sesi cookie panel **atau** access token `role=admin`.
- [x] ~~**[M] Layout panel + sidebar routing**~~ **SELESAI (PR #33, 10 Des 2026)** — blueprint `admin_panel` + halaman `/admin`, `/admin/properti`, `/admin/riwayat`, `/admin/pengguna`, `/admin/model`, `/admin/kualitas`, `/admin/pengaturan`. **Sisa**: halaman "search by budget" (rekomendasi budget `/recommend-budget` sudah ada di API cloud, UI web belum) — kartu baru.
- [x] ~~**[S] Dashboard: kartu angka**~~ **SELESAI (PR #33)** — properti, user, prediksi, kota di `/admin`.
- [ ] **[L] Dashboard: grafik** — harga rata-rata per kota, distribusi kategori, tren prediksi, sebaran harga (belum dibangun).
- [x] ~~**[S] Dashboard: tabel prediksi & user terbaru**~~ **SELESAI (PR #33)** — tabel ringkas di `/admin`.
- [x] ~~**[M] Data Properti: tabel + form CRUD lengkap**~~ **SELESAI (PR #33)** — `/admin/properti` + POST tambah/ubah/hapus.
- [x] ~~**[M] Riwayat Prediksi: list semua user + filter**~~ **SELESAI (PR #33)** — `/admin/riwayat` + filter.
- [x] ~~**[M] Pengguna: list + aktif/nonaktif**~~ **SELESAI (PR #33)** — `/admin/pengguna` + `is_active`.
- [x] ~~**[S] Model & Metrik: tampilkan `metrics.json` + info retrain manual**~~ **SELESAI (PR #33)** — `/admin/model`.
- [x] ~~**[S] Pengaturan/Profil admin + logout**~~ **SELESAI (PR #33)** — `/admin/pengaturan` + `/admin/pengaturan/sandi`.
- [ ] **[M] (opsional) Log aktivitas** — belum dibangun.

## 4. Backend & Database

- [x] ~~**[M] (kritis) Skema DB baru**~~ **SELESAI (migrasi 008-013)** — `users`, `refresh_tokens`, `history`, `percobaan_auth`, `kode_email` + sync akun.
- [x] ~~**[S] Seed akun admin via env**~~ **SELESAI** — `auth.pastikan_admin` (env `ADMIN_EMAIL`/`ADMIN_USERNAME`/`ADMIN_PASSWORD`); bootstrap tidak menimpa admin yang ada.
- [x] ~~**[M] (kritis) `POST /auth/register`**~~ **SELESAI** — + verifikasi email (kode 6 digit).
- [x] ~~**[M] (kritis) `POST /auth/login`**~~ **SELESAI** — hash password, cek `is_active`, rate-limit DB.
- [x] ~~**[L] (kritis) `POST /auth/refresh`**~~ **SELESAI** — rotasi + reuse detection (cabut family).
- [x] ~~**[S] `POST /auth/logout`**~~ **SELESAI** — revoke.
- [x] ~~**[M] Guard Bearer + role admin + is_active**~~ **SELESAI** — semua route `/admin/*` & API CRUD.
- [x] ~~**[M] History API**~~ **SELESAI** — `GET/POST/DELETE /history` per-user + isolasi antar-user (+ `POST /account/sync`).
- [x] ~~**[S] Proteksi endpoint CRUD properti yang sudah ada**~~ **SELESAI** — guard role.
- [x] ~~**[M] `GET /stats` diperluas**~~ **SELESAI** — user/prediksi, tren, sebaran kategori & verdict.
- [x] ~~**[M] API kelola pengguna**~~ **SELESAI** — `GET /api/users` + `PATCH /api/users/<id>` + reset-password admin.
- [x] ~~**[S] Keamanan**~~ **SELESAI** — rate-limit login (DB), `JWT_SECRET` via env, header aman, pesan error generik.
- [x] ~~**[S] `.env.example` + dokumentasi konfigurasi**~~ **SELESAI**.

## 5. ML, Cloud & Data

- [ ] **[S] `/predict`: terima `harga_diminta` opsional** + validasi (> 0)
- [ ] **[M] Blok `perbandingan` di response** — selisih Rp/%, verdict, keterangan; band ±10%/±25% dari satu konfigurasi
- [ ] **[S] Uji manual curl** — dengan/tanpa `harga_diminta`, edge case (0/negatif/teks)
- [ ] **[S] Validasi ambang band terhadap galat model per-kota** + dokumentasi keputusan — batas
  "cukup data" sudah diputuskan dan didokumentasikan (`docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §3/§5:
  **n≥100**, dari kurva belajar, bukan dari tier lama). Yang tersisa: mengecek band ±25 % di kartu
  Hasil terhadap galat nyata per wilayah — sekarang galat khas global ≈1,45× (MAE log10 0,159), jadi
  band ±25 % terlalu sempit untuk wilayah tipis data dan itu perlu catatan di UI atau dilonggarkan
- [x] ~~Validasi jumlah level peringatan ke user~~ **SELESAI 21–22 Okt** — lihat
  `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md`: 5 tier dihapus dari respons, jadi 2 tingkat
  (`cukup_data` + satu kalimat), garis aman n≥100, bendera asset dibangun dari model
- [ ] **[M→harus] Normalkan ejaan lokasi di `database/seed.py`** — **158 entitas menampung dua ejaan**
  (`Sidoarjo` + `Kabupaten Sidoarjo`) dan barisnya **dijumlahkan** di laporan, padahal model memperlakukan
  keduanya sebagai **dua kategori OneHot terpisah**. Dampak terukur (§5b dokumen diskusi): **21.169 baris
  (±33 % dataset)** ada di entitas berejaan ganda, dan **15 dari 118** bendera "aman" hari ini lolos garis
  100 **hanya karena dijumlahkan** (Kab. Cilacap: 146 gabungan, kategori terbesar 77). **Menormalkan nama
  di hulu tidak butuh satu baris data pun** — itu kenaikan akurasi gratis. Wajib sekalian cek arah peta
  untuk **26 inti nama** yang punya Kota *dan* Kabupaten (Bekasi, Bogor, Bandung, …) pakai kolom `sumber`,
  bukan pakai namanya. **Butuh reseed + training ulang → putuskan bersama dulu.**
- [ ] **[S] Bersihkan 7 nama / 58 baris yang belum terpetakan** — Daerah Istimewa Yogyakarta 45 (cuma
  beda ejaan dengan asset), Pasir 5, Madura 3, Kabupaten Pahuwato 2, Pangkajene 1, Papua Selatan 1,
  Kabupaten Mamuju Utara 1. Prioritas rendah. **27 nama / 940 baris area setingkat provinsi itu Lorong 2
  — sengaja tidak dipetakan, jangan "dibersihkan".** Daftar lengkapnya dicetak
  `python ml/build_wilayah.py --cek`.
- [ ] **[M] Lebarkan rentang estimasi yang ditampilkan** — `cloud_ml/app.py:82-83` memakai
  `harga*0,75` … `harga*1,25` yang **di-hardcode**, bukan hasil estimasi ketidakpastian model.
  Terukur 22 Okt di 12.930 baris uji: harga asli hanya jatuh **di dalam rentang itu 62 %** kasus
  (wilayah "aman" 64 %). Supaya 80 % tertutup perlu 0,63×–1,60×; supaya 90 % perlu 0,48×–2,06×.
  Pilih: lebarkan pakai faktor terukur (boleh berbeda per tingkat cakupan), atau tulis eksplisit
  "perkiraan awal, bukan jaminan harga". Detail: `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §11.5.
- [x] **[S] Bersihkan ekor data yang merusak MAE — aturannya sudah di `ml/train.py` (22 Okt),
  tinggal dijalankan ulang** — Ukur dulu sebelum motong, dan ternyata ada DUA kelas yang sebelumnya
  tidak kelihatan: **(1) harga per m2 yang mustahil** — 77 baris di atas Rp 1 miliar/m2, termasuk
  placeholder digit berulang (`111111111111111`, `999999999999`), Deli Serdang Rp 3,3 triliun,
  Kabupaten Malang Rp 1,325 triliun, Tangerang Selatan Rp 965 miliar untuk tanah 54 m2; dan
  **(2) `luas_m2 < 10`** — 39 baris yang di CSV aslinya tertulis `1.0` sementara `luas_bangunan`
  700 (jadi kolom luas tanah yang gagal parsing, hampir semuanya 99.co/rumah123).
  Aturan yang dipakai: buang bila `harga/luas_m2 > 1e8` ATAU `luas_m2 < 10` → **167 baris (0,26 %)**,
  dan **tidak ada wilayah yang jatuh dari garis 100** (118 tetap 118, sudah dicek untuk semua
  kandidat sampai ambang 5e7). Ditaruh di `load_and_clean()` bukan di `seed.py`: satu tempat,
  mencakup CSV union + DB + entri panel admin, dan berlaku tanpa reseed.
  **Efek sebenarnya, dinilai di set uji tetap 12.930 baris** (semua lengan dibuang hanya dari sisi
  latih — kalau tidak, metriknya turun cuma karena baris sulitnya hilang dari penggaris):
  MAE pada 12.894 baris wajar **Rp 595,5 jt → Rp 578,5 jt**, R²(rupiah) 0,690 → 0,708, galat >3×
  4,27 % → 4,09 %. Ambang 1e9 (99 baris) vs 1e8 (167 baris) tidak bisa dibedakan secara model,
  jadi dipilih yang lebih lebar karena alasan data, bukan angka.
  **Yang belum beres**: DB masih menyimpan 167 baris itu, jadi MAE yang masih dilaporkan publik
  adalah Rp 1,83 miliar — dua pertiga angka itu berasal dari **36 baris mustahil di set uji**.
  Setelah `train.py` dijalankan ulang, MAE kepala jadi ±Rp 0,62 miliar dan angka itu harus
  ditulis ulang di README/AGENTS/metrics.json (bukan kemajuan model — penggarisnya yang jadi jujur).
- [ ] **[M] `usia_bangunan` mencampur UMUR dan TAHUN — fitur ini tidak pernah benar untuk user**
  4.789 baris terisi (7,4 %); **3.117 di antaranya Tahun (2010–2026)**, 1.669 benar-benar umur,
  3 sisanya 100–200. 59.861 baris kosong lalu diimputasi median, dan median yang tersimpan di
  `cloud_ml/model/meta.json` adalah **2.010** — jadi **92,9 % baris latih membawa angka 2010**.
  Mobile hanya pernah mengirim 0 atau 10 (`kondisiUsia`, `home_screen.dart:15`) dan dua angka itu
  ada di **93 baris** seluruh dataset. Di model ter-deploy kolom ini tetap jadi pemisah di
  300/300 pohon dengan 239.867 simpul, ambangnya 0,5 … 2.025,5 — sebagian belajar dari blok tahun.
  Perbaikannya: normalisasi satuan (`> 1900 → tahun_ini − nilai`) **sebelum** imputasi median,
  bukan sesudah — urutannya yang menentukan. Sekalian cek `jumlah_kamar` (maks 405.000.000) dan
  `jumlah_kamar_mandi` (maks 934.000.000): model ter-deploy sudah membuat percabangan di
  202.500.002,5 dan 467.000.005,0 — ambang yang diciptakan placeholder, tidak akan pernah
  tersentuh input user mana pun tapi memecah pohon. `luas_bangunan` (bobot 46 %) sama: 9.876.543.000.
- [ ] **[S] Hapus 167 baris ekor dari `database/properti.db`** — butuh reseed (dan reseed
  menghapus entri `manual-web`), atau satu kali `DELETE FROM properti WHERE ...` dengan aturan yang
  sama. Sekarang model terlindungi karena filter ada di `load_and_clean()`, tapi angka di panel
  admin & laporan masih ikut tercemar.
- [ ] **[S] Keputusan produk: wilayah tanpa satu baris data pun** (112 entitas `wilayah.json`) —
  sekarang dapat peringatan yang sama dengan wilayah bern=40, padahal klaimnya berbeda. Pilihan:
  kalimat khusus / tetap begini / tolak prediksi. Ini juga gerbang untuk membuat tingkat ketiga.
- [ ] **[M] Naikkan 73 entitas di pita 25–99 ke atas garis 100** — butuh minimal **3.628 baris**
  (≈6 % dataset). Ini satu-satunya jalur yang terbukti menaikkan akurasi (§3 kurva belajar).
- [ ] **[S] Sambungkan QA ke generator**: tiap training ulang → `python ml/build_wilayah.py` →
  cek ringkasan `--cek` → sesuaikan angka yang dikunci `wilayah_service_test.dart` (kini 118)
- [ ] **[S] `provinsi` di DB belum dipakai untuk pelaporan per-provinsi** — 27 nama area setingkat
  provinsi di kolom `lokasi` (bagian Lorong 2 pada kartu bersih-bersih nama) semestinya pindah ke
  kolom `provinsi`
- [ ] **[S] Migrasi 004: sentroid `latitude`/`longitude` per kota di `cities`** + ekspor ke `meta.json`/endpoint `/cities` — fondasi pencocokan GPS (nearest-city) mobile; **`cities` kini 581 lokasi + provinsi (006)** → sentroid jadi pekerjaan berikutnya
- [ ] **[M] Endpoint `/cities` + dropdown kota mobile (581 lokasi, grup per provinsi)** — **dropdown
  sudah jadi via aset** (`mobile/assets/data/wilayah.json`: 34 provinsi → 515 kab/kota + GPS nearest),
  jadi kartu ini tinggal sisi servernya saja (satu sumber nama untuk web+mobile+audit; itu juga yang
  membuat pembersihan nama di `seed.py` jadi murah). ~~+ tampilan tier/peringatan di kartu Hasil~~
  **diganti**: yang dikirim sekarang `cukup_data` + satu kalimat, dan form sudah menandainya lebih
  dulu (kalau user memilih wilayah bern<100 catatan muncul sebelum menekan Hitung)
- [ ] ~~Selesaikan batch scrape rumah123~~ **SELESAI 16 Okt** — 331/331; rantai ulang union+REMAP→seed→train→audit sudah jalan (cadangan `properti.db.bak-pre-final-20261016`)
- [ ] **[S] Blok `subsidi` JSON acuan** — FLUS `subsidy_status=subsidi` (40.544 baris) belum dipakai; arsitektur disepakati, implementasi belum
- [ ] ~~Rute C / scraping decision gate~~ **SELESAI** — disetujui tim+dosen Okt 2026; 99.co 214 kota (habis) + rumah123 (berjalan), comply robots, delay ≥4s
- [ ] ~~Perluasan dataset nasional~~ **SELESAI (dosen: "seluruh kota, data apa adanya")** — union
  **595 nama lokasi / 64.650 baris** (= 403 kabupaten/kota resmi setelah nama dipetakan); kualitas
  disclosed lewat `cukup_data` + peringatan, bukan lewat memangkas kota (~~tier~~ diganti 22 Okt)
- [ ] ~~Master wilayah nasional + migrasi provinsi~~ **SELESAI** — tabel `cities` (nama, slug, provinsi) via `005` + `006_all_cities.sql`; `verify` lolos
- [ ] ~~Retrain nasional~~ **SELESAI** — R²=0,4915 / akurasi=0,8647 (metrik per-kota di `metrics.json`); penurunan vs 10 kota adalah konsekuensi "apa adanya" yang disetujui
- [ ] **[M] Provenance & kualitas data** — manifest per batch (sumber/lisensi/tanggal) di `dataset/README.md` sudah ada; deduplikasi lintas portal (99.co vs rumah123 kota sama) belum
- [ ] ~~Dokumentasi cara retrain manual~~ **SELESAI 22 Okt** — langkahnya di `AGENTS.md` "Urutan menjalankan"
  + `docs/DEPLOY-VPS.md`: `seed.py` → `train.py` → **`build_wilayah.py`** (baru) → upload `model/`
  (termasuk `cakupan_wilayah.json`) → restart service cloud

### Dokumentasi model di web — arahan dosen 29 Okt 2026

Rencana lengkap: **`docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md`**. Batasnya: web **tidak** melatih /
memproses; ia hanya membaca JSON+SVG statis. Angka dari pemeriksaan VPS 29 Okt ada di §2 dokumen itu.

- [ ] **[L] `ml/perbandingan.py`** → `ml/perbandingan_model.json` — kandidat dari jobsheet
  (`LinearRegression`, `SVR`, `KNeighborsClassifier`, `GaussianNB`, `SVC`) + `DecisionTree` +
  `HistGradientBoosting` + `DummyClassifier` (garis bawah **51,2 %**). Split wajib sama
  (`test_size=0.2`, `random_state=42`); `Scaler` di dalam pipeline untuk model yang butuh; SVR
  disubsampel/`LinearSVR` dan **dicatat di tabel**. **Tidak menulis ke `cloud_ml/model/`.**
- [ ] **[M] `ml/laporan.py`** → `web/static/dokumentasi/{dokumentasi.json,*.svg}` — jejak praproses
  8 langkah + 8 grafik (§5 dokumen rencana). Angka **dihitung**, tidak diketik. Selaraskan dulu
  **12.930 vs 12.897** baris uji.
- [ ] **[M] Rute `/dokumentasi` di `web/app.py`** — read-only; `web/requirements.txt` tetap
  `flask` + `flask-cors`; spanduk "dokumentasi lebih lama dari data" via `COUNT(*)`.
- [ ] **[S] Provenance** — hash joblib + md5 isi DB + versi pustaka + mesin di `dokumentasi.json`
  (joblib VPS & laptop **byte-identik**, sklearn 1.9.0 di keduanya — bukti 29 Okt).
- [ ] **[M] Prasyarat "dokumen = kenyataan"**: kode cloud di VPS tertinggal (`7cac1b7`+`5f73080`,
  respons masih `tier` 1–5) dan `cakupan_wilayah.json` belum ada. Deploy kode terbaru + file itu
  sebelum halaman dokumentasi dipublikasikan. **Butuh persetujuan** (menyentuh layanan hidup).
- [ ] **[S] Catat di dokumentasi** bahwa peringatan cakupan di mobile berasal dari aset
  `wilayah.json`, **bukan** dari field `cukup_data`/`peringatan` API (mobile tidak membacanya).

## 6. QA & Pengujian

- [ ] **[S] Perbarui test plan** — tambah cakupan perbandingan, landing, panel admin
- [ ] **[M] Susun ≥15–20 test case** (≥8 auth/riwayat/admin)
- [ ] **[M] Uji API auth** — register/login/refresh/reuse-detection/logout
- [ ] **[M] Uji isolasi riwayat antar-user + guard admin** (tanpa token/role salah/`is_active=0`)
- [ ] **[M] Uji fitur perbandingan** — tiap band + input kosong/aneh
- [ ] **[M] Uji Flutter (widget) + `flutter analyze`**
- [ ] **[S] Uji non-fungsional: latency `/predict` ≤ 3 dtk**
- [ ] **[M] Uji end-to-end** — login → prediksi → riwayat → admin melihat
- [ ] **[M] Bug log + laporan QA interim & final**

## 7. Dokumentasi & PM

- [ ] **[M] Update Proposal** — **status (§11) dan hasil model (§6.2/§10) sudah diperbarui** (terakhir 22 Okt, sekalian audit artefak lama); **yang belum**: peran di §1.2/§8.2 dan blok fitur perbandingan `harga_diminta` (fiturnya memang belum ada)
- [x] ~~**[S] Update Proposal §6.4**~~ **DITAMBAHKAN 29 Okt** — bagian "Dokumentasi model di web
  (rencana)" + koreksi label `kategori_harga`: **median per lokasi**, bukan "per-sentile per-kota"
- [ ] **[S] Sinkronkan angka pasca-training** — satu langkah yang sama untuk `ml/metrics.json`,
  README, AGENTS, FAQ/Disclaimer/landing, **dan** `web/static/dokumentasi/dokumentasi.json`
  (aturan "angka model berubah = satu commit" dari temuan T6)
- [ ] **[M] Update RENCANA-EKSEKUSI** — **§6 ekspansi nasional + catatan kualitas baris 22 Okt sudah disegarkan**; **yang belum**: kontrak `/predict` versi `harga_diminta`, skema `history`, fase landing & panel admin — semuanya menunggu implementasinya dulu
- [x] ~~**[S] Update `AGENTS.md`**~~ **TERUS DIIKUTI** — terakhir 22 Okt: aturan saring-ekor `train.py`, cacat satuan `usia_bangunan`, angka galat terukur, dan **koreksi penting: nilai bawaan `ML_URL` di kode adalah `127.0.0.1:8081`, bukan `10.0.2.2:8081`** (dokumen lama menulis yang kedua, sehingga jalan tanpa `--dart-define` di emulator dipastikan gagal)
- [ ] **[M] Wireframe v3** — 3 tab, `harga_diminta`, panel admin, landing
- [ ] **[S] Logbook mingguan** (rutin)
- [ ] **[M] Materi & skenario demo CP-4**
- [x] ~~**[S] Atribusi & lisensi dataset** (RPP §10)~~ **SELESAI** — `dataset/README.md` tabel "Sumber & atribusi" (5 sumber + lisensi/ToS + catatan kepatuhan)
- [x] ~~**[S] README cara menjalankan** (seed → train → cloud → web → mobile)~~ **SELESAI** — `README.md` §"Cara menjalankan" + `mobile/README.md` (baru ditulis 22 Okt, sebelumnya masih teks bawaan Flutter)

## 8. Infra & Integrasi

- [x] ~~**[S] Dokumentasi `adb reverse` :8080 & :8081** untuk device (saat auth aktif)~~ **SELESAI sebagian** — `:8081` terdokumentasi di `README.md`/`AGENTS.md`/`mobile/README.md`; `:8080` baru disebut satu baris "saat auth aktif", jadi ikut dilengkapi begitu endpoint auth jadi
- [x] ~~**[S] Regresi CORS & konektivitas Android**~~ **SELESAI (terverifikasi 21 Sep)** — `ml.soraven.web.id` `/health` 200, `/predict` 200 ±0,6 dtk, validasi field → 400; `usesCleartextTraffic` untuk dev laptop ✓ (`AndroidManifest.xml:8`). **Perlu diulang tiap deploy**, bukan status yang menetap
- [x] ~~**[M] (opsional) Deploy/tunnel cloud + web** untuk demo jarak jauh~~ **SELESAI** — VPS NAT + PM2 + Cloudflare Tunnel: `ml.soraven.web.id` (cloud :8081) dan `rumahpoint.soraven.web.id` (web :8080). Rinci + jebakan yang sudah ditemui: `docs/DEPLOY-VPS.md`

---

## Pembagian anggota (proposal — sesuaikan dengan nama asli)

| Anggota | Peran | Kategori (list) | Jumlah kartu |
|---------|-------|-----------------|--------------|
| P1 | PM + Web + Dokumentasi | Web — Landing, Web — Panel Admin, Dokumentasi & PM | 22 |
| P2 | Backend/DB + Infra (jalur kritis) | Backend & Database, Infra & Integrasi | 16 |
| P3 | Mobile | Mobile | 20 |
| P4 | ML/Cloud + QA | ML, Cloud & Data, QA & Pengujian | 15 |

- **P2 = jalur kritis** (auth JWT): mulai paling awal — membuka Login mobile, riwayat server, dan panel admin.
- **P4**: blok `perbandingan` cloud [S] dikerjakan awal; QA menyusul di fase akhir (komplementer).
- P1 memegang dokumen hidup (Proposal/RENCANA/AGENTS), logbook, dan materi demo CP-4.
- Jumlah kartu ≠ beban kerja: P1 banyak kartu kecil, P2 sedikit tapi berisiko tinggi.
- Di Workel, kartu di-assign ke anggota setelah mereka bergabung ke workspace (assignee harus member).

---

## Urutan kritis (untuk penjadwalan)

1. **Backend auth** (kategori 4) → membuka **Login mobile**, **riwayat server**, dan **panel admin**.
2. **Blok `perbandingan` cloud** (kategori 5) → membuka **kartu Hasil perbandingan** di mobile.
3. Sisanya (landing, Home/Profile, grafik dashboard, dokumen) dapat dikerjakan paralel.

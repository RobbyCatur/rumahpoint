# HASIL AUDIT DOKUMEN + CATATAN TEMUAN — 22 Okt 2026

Dua tugasku dari PM selesai: **(1)** seluruh dokumen diperiksa dan artefak lama dibetulkan, **(2)** temuan
dicatat di berkas ini untuk dibahas. Bagian 1 sudah dikerjakan dan **sudah ter-commit**; bagian 2
**tidak kutambal diam-diam** karena tiap butirnya mengubah angka publik atau perilaku produk.

Legenda pelaku: **A1** mobile · **A2** ML+cloud · **A3** QA · **A4** backend/DB+dokumen.

---

## 1. Artefak lama yang sudah dibetulkan

Semua angka di kolom "sekarang" saya ukur sendiri hari ini (bukan menyalin dari dokumen lain): query
langsung ke `database/properti.db`, hitung baris CSV, baca `cakupan_wilayah.json`, dan buka kode aslinya.

| Berkas | Dulu tertulis | Sekarang | Cara saya memastikannya |
|---|---|---|---|
| `dataset/README.md` baris 4 | union **64.323 baris / 572 lokasi** | **64.650 baris / 595 nama lokasi** | hitung kolom CSV langsung |
| `dataset/README.md` §Kolom seragam | tidak menyebut saring-ekor | aturan + hasilnya ditulis (167 baris dibuang, yang melatih **64.483**) | `python ml/train.py` dijalankan? **tidak** — angkanya dari `load_and_clean()` yang saya panggil langsung |
| `dataset/README.md` judul § | "**Disclosure** kualitas data" | "**Pengungkapan** kualitas data" (+ rujukan §lama dibetulkan) | — |
| `dataset/README.md` + `RENCANA-EKSEKUSI` §6 | `cakupan_514.csv` = 376 berdata / 139 nol / 26 kembar | isinya **515 baris = 399 berdata + 116 NOL** dan file itu **susulan batch**, jadi angkanya bukan hari ini (hari ini 112 entitas nol) | baca isi CSV |
| `dataset/README.md` §baru | — | bagian **"Aset non-data"** mencatat `batas.json` + sumber + lisensinya yang masih dua versi | baca `tools/*.js` + situs geoBoundaries |
| `Proposal` §6.2 | "MAE rupiah Rp 1,83 M — angka ini besar karena sebaran harga nasionalnya lebar" | ditulis apa adanya: **dua pertiga MAE itu adalah 36 baris mustahil di set uji**; bentuk galat user (≤1,18× / ≤1,48× / ≤2,06×) ditambahkan | `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §11–12 |
| `Proposal` §11 | pembersihan nama = "**34 nama provinsi** + 158 ejaan ganda" | **27 nama = Lorong 2 (sengaja, bukan bug)** + **7 nama / 58 baris** benar-benar belum terpetakan, **158 ejaan ganda** disebut terpisah | `python ml/build_wilayah.py --cek` |
| `Proposal` §10 | `metrics.json` seolah-olah terkini | ditulis: isinya masih **training 20 Okt**, akan bergeser setelah training ulang | tanggal berkas + isinya |
| `RENCANA-MINGGUAN` Mg 8 (CP-2) | "model baseline terjaga (**R² 0,85 / akurasi 93,3 %**)" | target itu mustahil lagi → garis awal **0,4915 / 86,47 %** | `ml/metrics.json` |
| `RENCANA-MINGGUAN` Mg 13 | kriteria "…atau **baseline 7 kota** beserta keterbatasan tercatat" sebagai cabang cadangan | cabang itu dicoret — ekspansi nasional sudah dieksekusi | — |
| `RENCANA-EKSEKUSI` §6 | sisa pekerjaan: "penutupan **139** entitas nol" | **112** (515 entitas `wilayah.json` − 403 yang punya baris) | `cakupan_wilayah.json` |
| `AGENTS.md` §Goal | "SUDAH jalan — **dataset union 7 kota**" | angka hari ini + bendera cakupan + saring-ekor | DB & CSV |
| `AGENTS.md` §Model | "8 dari 10 meleset **≤1,6×**, 1 dari 10 **≤2,06×**" | **3 dari 4 ≤1,48×** dan **9 dari 10 ≤2,06×** — kalimat lama salah kutub (p90 berarti 9 dari 10, bukan 1 dari 10) dan 1,6× tidak pernah terukur | persenil terukur: 1,18 / 1,48 / 2,06 / 25,0 pada [50,75,90,99] |
| `AGENTS.md` + `BACKLOG` §1 | routing: "**`/` login** + `/hasil`" | `/` = **onboarding/sambutan**; `/login` dan `/forgot-password` rute terpisah; **tidak ada `redirect`** | `mobile/lib/router.dart` |
| `AGENTS.md` §Urutan | "Emulator: `ML_URL` default `http://10.0.2.2:8081`" | **salah** — bawaan kode `http://127.0.0.1:8081`; di emulator jalan tanpa `--dart-define` pasti gagal | `prediction_remote_datasource.dart:11` |
| `AGENTS.md` §Struktur | "`services/` = wilayah_service, location_service" | `data/services/` (lapisan data, bukan presentation) | `find lib` |
| `mobile/README.md` | teks bawaan `flutter create` ("A new Flutter project", tautan learn.flutter.dev) | ditulis ulang: cara jalan 3 mode, struktur, aset, test yang mengunci 118 | — |
| `dataset/audit_cakupan.py` | `AMAN, RINGAN, LV2, LV3 = 150,100,50,10` tanpa keterangan | diberi catatan: skala **lima tingkat lama**, produk hanya kenal n≥100; **tidak kuubah nilainya** supaya `cakupan_514.csv` tidak berubah makna | — |
| `docs/DEPLOY-VPS.md` | "disk ≥ 5 GB (model ± 84 MB)" | + peringatan: joblib di **disk laptop** ini ±1,5 GB, yang di repo ±84 MB — `rsync ./` mengirim yang besar ke VPS | `wc -c` vs `git cat-file -s` |
| `docs/BACKLOG.md` | ±14 kartu sudah selesai masih `[ ]` | ditandai `[x]` dengan bukti berkas:baris, dan spesifikasi yang tidak jadi ditulis apa adanya | lihat bagian 3 di bawah |

**Yang saya ubah di dokumen **tidak** mengubah produk:** tidak ada satu pun berkas `lib/`, `cloud_ml/`,
`web/`, `database/` yang saya sentuh isinya. `train.py` dan `seed.py` **tidak kujalankan** (yang kedua
destructive: menghapus DB dan entri `manual-web`).

---

## 2. Temuan yang TIDAK kubetulkan — butuh keputusan tim

Dua pertama adalah temuan yang muncul saat mencari jalan membersihkan ekor harga; sisanya hasil audit dokumen.
Setiap butir: apa faktanya, mengapa penting, pilihannya apa.

### T1 · `usia_bangunan` mencampur UMUR dan TAHUN — dan fitur ini tidak pernah benar untuk pengguna
- **Fakta**: dari 4.789 baris yang terisi, **3.117 adalah tahun (2010–2026)** dan **1.669 benar-benar umur**;
  59.861 baris kosong lalu diimputasi median, dan median di `meta.json` = **2.010**. Jadi **92,9 % baris latih
  membawa angka 2010**. Gawai hanya pernah mengirim **0 atau 10** (`kondisiUsia`, `home_screen.dart:15`) dan
  dua angka itu ada di **93 baris** seluruh dataset.
- **Bukti di model yang sekarang melayani user**: kolom ini tetap dipakai memecah pohon di **300/300 pohon**,
  239.867 simpul, ambang **0,5 … 2.025,5** — sebagian percabangan belajar dari blok tahun.
- **Mengapa penting**: yang dikirim pengguna (0/10) berada di luar blok tempat model belajar. Memperbaiki
  satuannya **menggeser prediksi yang diterima pengguna sekitar +20 %** — dan pada ujiku di Surabaya,
  "Bekas" jadi lebih mahal dari "Baru", yang terbalik dari logika.
- **Pilihan**: (a) normalisasi satuan `> 1900 → tahun_ini − nilai` **sebelum** imputasi median (urutan
  menentukan) + putuskan arah Baru/Bekas; (b) buang fitur ini dari model; (c) biarkan dan tulis sebagai
  keterbatasan di Proposal. **Aku tidak berani memilih (a) tanpa latihan ulang yang disetujui tim.**

### T2 · Nilai placeholder menjadi ambang percabangan yang nyata
- **Fakta**: `jumlah_kamar` maksimum **405.000.000**, `jumlah_kamar_mandi` **934.000.000**, `luas_bangunan`
  **9.876.543.000** — semuanya digit berulang dari sumber, bukan angka properti. Model ter-deploy sudah
  membuat percabangan di **202.500.002,5** dan **467.000.005,0**. `luas_bangunan` memegang **bobot 46 %**.
- **Mengapa penting**: ambang itu tidak akan pernah tersentuh input pengguna, tapi ia memecah pohon dan
  mencuri kapasitas belajar dari fitur yang berarti.
- **Pilihan**: perluas aturan saring-ekor ke kolom fitur (satu tempat, di `load_and_clean()` — seperti yang
  sudah kita lakukan untuk harga/luas), atau normalisasi di hulu. Ini pertanyaan yang sama dengan T1:
  **saring di hilir atau bersihkan di hulu.**

### T3 · Dua teks antarmuka mengklaim hal yang belum ada
- `privacy_screen.dart:86`: *"Data prediksi Anda digunakan untuk meningkatkan akurasi model Machine Learning
  kami."* — **tidak benar**: riwayat masih lokal, dan tidak ada saluran dari gawai ke data latih.
- `settings_screen.dart:55`: *"Gunakan cache SQLite (Mode Offline)"* — riwayat disimpan lewat
  **`shared_preferences`**; **tidak ada SQLite di aplikasi**.
- **Mengapa penting**: yang pertama adalah **pernyataan kebijakan**, bukan kosmetik; yang kedua membuat
  pengguna (dan dosen yang membaca kode) mengira ada mesin yang tidak ada.
- **Pilihan untuk privasi**: hapus kalimatnya, **atau** bangun saluran itu. Jangan dibiarkan. Aku tidak
  mengubah teks kebijakan atas nama produk — itu keputusan tim.

### T4 · Aset peta 2,1 MB ada di repo dan di APK, tapi pembangkitnya tidak ada di repo
- `mobile/assets/data/batas.json` (±2,1 MB) **ter-commit** dan terdaftar di `pubspec.yaml:78`, dipakai
  `WilayahService.locate()` untuk menentukan wilayah dari GPS (**poligon dulu, centroid sebagai cadangan**).
- Skripnya — `tools/build_batas.js` (simplifikasi poligon dari geoBoundaries IDN ADM2) dan `tools/fix_pusat.js`
  (perbaikan titik pusat kabupaten yang dobel dengan kotanya) — **belum pernah di-`git add`** (`?? tools/`).
- **Lisensinya dua versi**: situs geoBoundaries menyebut **CC BY 4.0**, komentar di skrip menulis **ODCL**.
  Keduanya menuntut atribusi, tapi tidak bisa dipakai sambil ditebak.
- **Dampak lain**: dokumen kita (`AGENTS.md`, `README.md`, `Proposal`) **tidak pernah** menyebut `batas.json`
  sama sekali, dan hanya menulis "GPS → kab/kota terdekat" — padahal jalurnya poligon.
- **Pilihan**: commit `tools/` (ukurannya kecil; ini naskah, bukan data) + damaikan catatan lisensi +
  cantumkan `batas.json` di Proposal §10 (atribusi pihak ketiga, RPP §10). Perlu restu pemilik kodenya
  (A1/Febri?) karena ini hasil kerja orang lain yang belum pernah masuk cabang mana pun.

### T5 · Tiga "model" berbeda beredar dan belum terbukti mana yang melayani pengguna
| Tempat | Ukuran | Status |
|---|---|---|
| `cloud_ml/model/*.joblib` di **disk laptop** | regresi **1,0 GB** + klas **496 MB** | ini yang **sudah kutebus** mereproduksi `metrics.json` persis (split `test_size=0.2`, `random_state=42`) |
| `cloud_ml/model/*.joblib` yang **ter-commit di git** | **70 MB** + **14,5 MB** | grup lain — bukan hasil training 20 Okt |
| model di **VPS** | belum kuukur | yang benar-benar menjawab `/predict` pengguna |
- **Mengapa penting**: seluruh angka akurasi yang kita tulis di UI berasal dari grup yang pertama, sedangkan
  yang di repo adalah grup kedua. Kalau deploy berikutnya mengambil dari repo, pengguna dapat model lain.
- **Pilihan**: putuskan **satu** sumber yang sah (saranku: hasil `train.py` di laptop + `build_wilayah.py`,
  di-upload berempat bersama `meta.json`/`cakupan_wilayah.json`, seperti yang sudah ditulis di `AGENTS.md`),
  lalu verifikasi isi VPS dengan `ls -l` di server. Aku **tidak** menyentuh repo joblib dan tidak.deploy.

### T6 · `metrics.json` dan semua "angka kepala" akan berubah pada training berikutnya — harus barengan
Sekarang angka yang sama tertulis di **enam** tempat: `ml/metrics.json`, `README.md`, `AGENTS.md`,
`Proposal` §6.2/§10/§11, `mobile/lib/screens/faq_screen.dart`, `disclaimer_screen.dart`, dan kartu statistik
di beranda `web/app.py:136-138`. Setelah saring-ekor + (mungkin) T1/T2, MAE kepala pindah dari
**Rp 1,83 miliar → ±Rp 0,62 miliar**. Kalau hanya satu tempat yang diperbarui, tim dan pengguna akan
dibohongi oleh versi yang tertinggal — **itu persis cacat yang baru saja kita bersihkan**.
- **Aturan yang kusarankan**: satu commit "angka model" yang mengubah ketujuh tempat itu sekaligus,
  atau jangan ubah sama sekali.

### T7 · 17 nama lokasi tidak dikenal model — diprediksi tanpa sinyal lokasi
Model mengenali **578** kategori `lokasi`, `meta.json` menyebut **595** nama → **17 nama (20 baris)**
diprediksi seakan-akan lokasinya tidak ada. Hari ini tidak ada satu pun yang berstatus "aman", jadi belum
berbahaya. **Jangan sampai berubah setelah reseed/remap** — cek `build_wilayah.py --cek` sebelum deploy.

### T8 · "Login wajib untuk semua fitur" belum berbentuk perlakuan
`GoRouter` (`mobile/lib/router.dart`) **tidak punya `redirect`**: `/beranda`, `/riwayat`, `/profil`, `/hasil`
bisa dibuka tanpa login, dan `login_screen.dart:44` hanya `context.go('/beranda')` tanpa memanggil backend.
Ini **cocok dengan roadmap** (auth memang belum dibangun), tapi tidak cocok dengan klaim desain di
`AGENTS.md`/Proposal. QA (A3) sebaiknya menulis test case-nya sekarang, supaya gerbangnya ikut diuji saat
endpoint auth jadi.

### T9 · Tombol "Unduh APK" menunjuk teks, bukan berkas
Beranda `web/app.py:166` menulis *"APK Rumah Point — segera tersedia"* dan **tidak ada satu pun berkas
`.apk`** di luar `mobile/build/`. Halaman **Panduan Pengguna** juga belum ada route-nya. Untuk demo CP-4
ini jadi pekerjaan nyata (build + hosting), bukan dokumen.

### T10 · Penumpukan berkas yang tidak kuhapus
`database/properti.db.bak-pre-integrasi-20261015` (372 KB), `-pre-final-20261016` (4,7 MB),
`-pre-pinhome-20261016` (5,0 MB) · `dataset/raw_sources/r123_pdp.html` + `srp_rumah.xml` (sisa uji
scraper) · `cloud_ml/model/city_tiers.json` (**tidak dibaca siapa pun** — yang dibaca adalah key
`city_tiers` di dalam `meta.json`). Semuanya **sengaja kubiarkan**: sebagian mungkin masih jadi
satu-satunya jalan kembali kalau reseed gagal. Perlu keputusan: simpan di luar repo, atau hapus.

### T11 · `harga_diminta` ada di mana-mana di dokumen, nol di kode
Kata itu muncul di Proposal, RENCANA-EKSEKUSI, RENCANA-MINGGUAN, BACKLOG (4 kartu) dan kontrak `/predict`,
tetapi **tidak ada satu pun barisnya** di `mobile/lib`, `cloud_ml/app.py`, atau `web/app.py`. Kartu Hasil
karena itu **belum punya blok perbandingan** (di `result_screen.dart` hanya ada baris "Rentang: …"). Bukan
cacat — tapi daftar "sedang dikerjakan" kita terlalu luas dibanding yang benar-benar dikerjakan.

---

## 3. Keputusan yang kupinta di pertemuan (urut dari yang paling banyak melepas pekerjaan lain)

1. **Satu kali reseed + training ulang yang disetujui tim** — menampung sekaligus: normalisasi 158 ejaan
   ganda (temuan 21 Okt, bukti di `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §5b: **15 dari 118** wilayah
   "aman" lolos garis 100 hanya karena dua ejaan dijumlahkan), buang 167 baris ekor dari DB, dan perbaikan satuan `usia_bangunan`
   (T1) + placeholder (T2). Ini satu-satunya pintu menuju angka yang jujur, dan semuanya menunggu di sini.
2. **Arah Baru/Bekas** — kalau T1 dikerjakan, model bisa menyebut rumah "Bekas" lebih mahal dari "Baru".
   Terima apa adanya (data yang bicara) atau paksakan arah lewat bentuk fitur? Ini keputusan produk, bukan teknis.
3. **Saring di hilir vs bersihkan di hulu** — aturan ekor sekarang di `train.py` (hilir). Apakah T2 ikut
   ke sana, atau semua pindah ke `seed.py` (hulu)? Jangan dua-duanya tanpa aturan jelas.
4. **Teks privasi & label SQLite (T3)** — hapus klaimnya atau bangun salurannya.
5. **`tools/` masuk repo + lisensi `batas.json` (T4)** — perlu restu penulis skripnya.
6. **Mana model yang sah (T5)** — dan siapa yang memverifikasi isi VPS.
7. **Rentang ±25 % yang tampil di layar** — sekarang hanya menutupi **62 %** harga asli; perlebar ke
   0,48×–2,06× (90 %) atau tulis "perkiraan awal, bukan jaminan harga"?
8. **Wilayah tanpa data (112 entitas)** — dapat peringatan yang sama dengan wilayah bern=40 padahal
   klaimnya berbeda; ini juga gerbang tingkat ketiga.
9. **Aturan "angka model berubah = satu commit"** (T6) supaya tidak ada lagi UI yang tertinggal.

---

## 4. Status repo

- Cabang **`feat/ambang-peringatan-wilayah`** — **11 commit di depan `main`**, 0 di belakang, sudah di-`push`.
 Commit hari ini: `bde087e` (saring-ekor di `train.py`) · `d20b303` (audit dokumen) · `97a476f` (aset `batas.json`).
- **PR belum dibuka** dan **belum di-merge** — atas kesepakatan, itu keputusan PM.
- `docs/` dan `tmp/` **ter-gitignore**: berkas ini dan dokumen diskusi tidak ikut repo; dibagikan terpisah.
- Naskah pengukur yang jadi dasar bagian 1 & 2: `tmp/ukur_ekor.py` (set uji tetap, lengan A/B/D/E) dan
  `tmp/ukur_usia.py` (satuan usia + perbandingan dengan joblib ter-deploy). **`tmp/ukur_peningkatan.py`
  jangan dipakai** — ia menghasilkan "MAE turun 57 %" dan "R² −0,001" karena dua bugnya sendiri
  (set uji per lengan; R² rupiah vs log10 dicampur). Koreksinya tercatat di
  `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md` §12.3.
- **Peringatan tetap berlaku: `git add -A` / `git add .` berbahaya di repo ini** (joblib 1,5 GB + backup DB).
  Semua commit di atas men-stage berkas satu per satu dengan nama paths-nya.

---

## 5. Tambahan 29 Okt 2026 — pemeriksaan VPS (bukan audit dokumen)

Dijalankan atas permintaan PM, **read-only**, via `ssh -p 46322 root@143.20.199.50` (hostname
`robbycatur`). Endpoint ini berbeda dari yang tertulis di `DEPLOY-VPS.md`; dokumen itu sudah dikoreksi.

**Yang terbukti baik — T5 sebagian terjawab:**

- Isi tabel `properti` di server **identik** dengan mesin kerja: md5 `fbc0d272…`, 64.650 baris,
  595 lokasi, `manual-web` = 0.
- Kedua `.joblib` **byte-identik** (sha256 `467f9e9e…` dan `09110322…`); `meta.json` beda byte tetapi
  **hash kanonik sama** (`4d680316…`). Jadi artefak yang diukur di laptop = artefak yang melayani user.
- `sklearn` 1.9.0 di kedua mesin (penentu kompatibilitas *pickle*). `numpy`/`pandas`/`joblib` beda minor.

**Temuan baru:**

- **T12 · Kode cloud di server tertinggal.** ✅ **Selesai 29 Okt 2026.** Checkout `7cac1b7` + `5f73080`;
  `/predict` membalas `tier` 1–5 (`TIER_LABEL`). Kini berkas disalin dari
  `feat/ambang-peringatan-wilayah` via `scp` (VPS tanpa kredensial GitHub), `pm2 restart` kedua layanan,
  dan `/predict` membalas `cukup_data` + `peringatan`. Setelah kunci SSH dipasang dan URL remote
  dialihkan ke SSH, PR #9 di-merge dan server di-`pull` ke **`6747cd7`** — working tree bersih, joblib
  tetap di disk (sha256 sama) dan sudah keluar dari index git (commit `121bf48`).
- **T13 · `cakupan_wilayah.json` tidak ada di server.** ✅ **Selesai 29 Okt 2026.** Diunggah bersama kode
  baru (sha256 `e3c2e17c…`, 9.977 B); 403 entri, 118 aman. Tanpa file ini API akan jatuh ke nama mentah
  `meta.json` dan tidak sepakat dengan aset mobile.
- **T14 · Mobile tidak membaca `cukup_data`/`peringatan`.** `prediction_model.dart` hanya memetakan
  `confidence`, `rentang_bawah/atas`, dan estimasi. Sumber peringatan cakupan di aplikasi adalah aset
  `wilayah.json`. Klaim "API membuka kualitas ke user" harus dibaca sebagai "form/aset yang membuka".
- **Kapasitas server (diukur ulang 29 Okt 2026):** 2 vCPU / 4,0 GB RAM + swap 2,0 Gi. Saat menganggur
  781 MB terpakai / 3,3 Gi tersedia, tetapi swap **penuh** karena model 1,5 GB ter-swap keluar;
  setelah `pm2 restart` cloud: 2,6 Gi terpakai, swap 175 MB. Jadi hambatannya **bukan RAM** — 3,3 Gi
  cukup untuk latih 2–3 GB — melainkan kotak yang dipakai aplikasi lain (`bot`, `spinwheel`, `web`) dan
  2 vCPU. Keputusan tetap: latih di **laptop** (dibuktikan setara lewat hash di atas); kalau harus di
  VPS, matikan `rumahpoint-cloud` lebih dulu.

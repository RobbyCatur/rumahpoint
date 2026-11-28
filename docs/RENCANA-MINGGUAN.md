# RENCANA MINGGUAN — Rumah Point (Minggu 6–16)

Pembagian kerja per minggu untuk **11 minggu ke depan** (Mg 6 s.d. Mg 16), basis kartu di `docs/BACKLOG.md`.
Penomoran minggu **relatif** (kalender 16 minggu, proposal §8.1); tanpa tanggal agar aman bila kalender kampus bergeser.

**Milestone (mengikuti proposal §8.1 & QA §7):** CP-2 akhir Mg 8 · CP-3 akhir Mg 12 · QA draf Mg 9 / interim Mg 12 / final Mg 15 · **Demo Day CP-4 Mg 16**.

**Peran:** P1 = PM + Web (Landing & Panel Admin) + Dokumentasi · **P2 = Backend/DB + Infra (jalur kritis)** · P3 = Mobile · P4 = ML/Cloud + QA.

## Ringkasan

| Mg | Tema | Milestone |
|----|------|-----------|
| 6 | Fondasi auth + blok perbandingan cloud + UI Login | — |
| 7 | Refresh/reuse + auto-refresh mobile | Kontrak auth beku |
| 8 | Integrasi login↔riwayat + admin dimulai | **CP-2** |
| 9 | Riwayat penuh + dashboard admin + QA draf | QA draf |
| 10 | Home/Form mobile + grafik admin + uji API auth | — |
| 11 | Hasil perbandingan + CRUD admin lengkap | Fitur inti lengkap |
| 12 | Riwayat lanjutan + panel admin rampung | **CP-3** + QA interim |
| 13 | Dataset v2 bersyarat + Profile + landing rampung | Model v2 (bila ekspansi disetujui) |
| 14 | Polish + uji end-to-end + dokumen final | — |
| 15 | Hardening + QA final + materi demo | QA final / freeze rilis |
| 16 | Demo Day | **CP-4** |

---

## Minggu 6 — Fondasi auth, blok perbandingan, UI Login

- **P2 (kritis):** skema DB baru `users`, `refresh_tokens`, `history` (+ kolom `harga_diminta`, verdict/selisih); seed akun admin via env (`ADMIN_EMAIL`/`ADMIN_PASSWORD`); `POST /auth/register` + `POST /auth/login` (hash password, cek `is_active`).
- **P3:** struktur 3 tab (Home/Riwayat/Profile) + routing `go_router`; layar **Login** (UI, validasi, error generik) — belum tersambung, mengikuti kontrak `RENCANA-EKSEKUSI` §4.
- **P4 (membuka kartu Hasil):** blok `perbandingan` di `/predict` — terima `harga_diminta` opsional (validasi > 0), selisih Rp/%, verdict, keterangan, band ±10%/±25% dari satu konfigurasi.
- **P1:** update `RENCANA-EKSEKUSI` (kontrak `/predict` final + skema `history`) & `AGENTS.md`; mulai landing (hero, "cara kerja"); logbook Mg 6.
- **Kriteria selesai:** register/login lolos uji curl; `/predict` membalas blok `perbandingan`; layar Login jadi (belum tersambung).

## Minggu 7 — Refresh/reuse + auto-refresh mobile + validasi band

- **P2 (kritis):** `POST /auth/refresh` (rotasi + reuse detection → cabut family) + `POST /auth/logout`; guard Bearer + role admin + `is_active` (kerangka) → **kontrak auth dibekukan**.
- **P3 (kritis):** `flutter_secure_storage` untuk refresh token; interceptor `dio`: 401 → refresh sekali → retry → gagal ke Login; layar **Register**; sambungkan Login/Register ke backend.
- **P4:** uji manual curl `/predict` (dengan/tanpa `harga_diminta`; edge case 0/negatif/teks); validasi ambang band vs galat model per-kota + dokumentasi keputusan; inventarisasi kandidat data Rute A tanpa mengambil data baru.
- **P1 + P4:** jalankan **decision gate Rute C**: dokumentasikan keputusan tim/dosen untuk sumber yang akan dipakai, ToS, `robots.txt`, lisensi, privasi, atribusi, dan rate-limit. Tanpa persetujuan, tidak boleh ada scraper, pengambilan data otomatis, atau deployment Rute C. **→ SUDAH LULUS (Okt 2026): disetujui tim+dosen; 99.co 214 kota selesai, rumah123 berjalan, FLUS CC0; rincian di `dataset/README.md` §Sumber.**
- **P1:** landing lanjut (fitur, kartu metrik model, FAQ, footer); update Proposal §11; logbook.
- **Kriteria selesai:** login → auto-refresh jalan saat access kedaluwarsa; refresh token lama (reuse) tercabut; keputusan Rute C terdokumentasi (disetujui atau ditolak/ditunda).

## Minggu 8 — CP-2 Milestone 1

- **P2:** History API (`GET/POST/DELETE /history` per-user + isolasi antar-user); proteksi endpoint CRUD properti existing dengan guard role → **backend auth + riwayat lengkap**.
- **P3:** alur Login→Home; **simpan hasil prediksi ke riwayat server** + fallback lokal saat offline → **mobile auth + riwayat dasar selesai**.
- **P4:** sesuai hasil decision gate Mg 7 — bila disetujui: mulai perluasan dataset (Rute A prioritas; Rute C hanya jika gate meloloskan) + retrain draf + evaluasi per-region. Bila belum: kelayakan sumber tetap dikaji tanpa mengambil data; baseline 7 kota terjaga.
- **P1:** mulai panel admin: `/admin/login` + layout panel + sidebar routing.
- **CP-2 (akhir minggu):** login/register end-to-end mobile→backend, riwayat tersimpan server-side, blok perbandingan aktif, model baseline terjaga. **Angka targetnya sudah diganti (Okt 2026):** target lama di kriteria ini (R² 0,85 / akurasi 93,3 %) adalah angka **baseline 7 kota** — setelah ekspansi nasional "apa adanya" garis awalnya **R² 0,4915 / akurasi 86,47 %**, dan itulah yang harus dijaga, bukan 0,85/93,3 % (tidak akan tercapai lagi tanpa membuang kota, yang justru dilarang keputusan dosen). Demo internal singkat.

## Minggu 9 — Riwayat penuh, dashboard admin, QA draf

- **P3:** Riwayat: sinkron server + cache offline (`shared_preferences`, badge "data lokal").
- **P2:** `GET /stats` diperluas (jumlah user/prediksi, tren, sebaran kategori & verdict); API kelola pengguna (list + aktif/nonaktif).
- **P1:** Dashboard panel: kartu angka (properti, user, prediksi, kota) + tabel prediksi & user terbaru.
- **P4:** **QA draf (sesuai jadwal proposal):** perbarui test plan + susun ≥ 15–20 test case (≥ 8 auth/riwayat/admin).
- **Kriteria selesai:** riwayat mobile tampil dari server + tetap terbaca offline; angka dashboard hidup.

## Minggu 10 — Home/Form mobile, grafik admin, uji API auth

- **P3:** Home (sapaan + CTA "Analisis Harga Rumah" + kartu "Analisis Terakhir" + daftar kota didukung); Form: field opsional `harga_diminta` (validasi > 0).
- **P1:** dashboard grafik (harga rata-rata per kota, distribusi kategori, tren prediksi, sebaran harga).
- **P2:** keamanan (rate-limit login, pesan error generik, `JWT_SECRET` via env) + `.env.example` + dokumentasi konfigurasi.
- **P4:** uji API auth (register/login/refresh/reuse-detection/logout) + bug log.
- **Kriteria selesai:** Home & Form sesuai wireframe v3; endpoint auth lolos test case QA.

## Minggu 11 — Kartu perbandingan Hasil + CRUD admin lengkap

- **P3 (kritis):** Hasil: kartu perbandingan (selisih Rp & %, verdict, keterangan + rentang ±25% + disclaimer galat model); bedakan label kategori ("Posisi di pasar {kota}") vs verdict perbandingan; rekomendasi rule-based diperluas sesuai arah selisih.
- **P1:** Data Properti (tabel + form CRUD lengkap); Riwayat Prediksi (list semua user + filter user/kota/verdict/tanggal).
- **P2:** dukungan integrasi panel admin (perbaikan bug temuan P1); log aktivitas (opsional).
- **P4:** uji isolasi riwayat antar-user + guard admin (tanpa token/role salah/`is_active=0`); uji fitur perbandingan tiap band + input kosong/aneh.
- **Kriteria selesai:** fitur inti produk (prediksi + perbandingan + riwayat) lengkap di mobile.

## Minggu 12 — CP-3 Milestone 2

- **P1:** Pengguna (list + aktif/nonaktif); Model & Metrik (`metrics.json` + info retrain manual); Pengaturan/profil admin + logout → **panel admin lengkap**.
- **P3:** Riwayat lanjutan: filter (tanggal, kota, verdict, rentang harga) + urut + grouping per bulan + cari kota; aksi item (tap detail, swipe hapus + konfirmasi, "Analisis ulang" prefill form, bagikan teks); empty state + CTA ke form.
- **P4:** uji Flutter (widget) + non-fungsional latency `/predict` ≤ 3 dtk + **laporan QA interim**.
- **P2:** perbaikan bug interim + buffer.
- **CP-3 (akhir minggu):** integrasi login↔riwayat↔prediksi, admin CRUD + statistik, uji interim. Demo internal.

## Minggu 13 — Dataset v2 bersyarat, Profile, landing rampung

> **Catatan status Okt 2026**: ekspansi nasional SUDAH dieksekusi lebih awal (keputusan dosen "seluruh kota, data apa adanya") — union di DB **595 nama lokasi / 64.650 baris** (= **403** kabupaten/kota resmi; batch rumah123 331/331 tuntas 16 Okt + REMAP dua lorong), `cities`+provinsi via migrasi 005–006, retrain **R²=0,4915 / akurasi=0,8647**, cakupan **118 dari 515** wilayah berdata ≥100 baris. ~~tier 5 level aktif di `/predict`~~ → **direvisi 21 Okt**: dua tingkat (`cukup_data` + satu kalimat peringatan), bendera di form dibangun dari model lewat `python ml/build_wilayah.py`; dasar angkanya kurva belajar (`docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md`). Sisa: deduplikasi lintas portal, pembersihan nama lokasi di `seed.py` (**158 entitas dua ejaan** yang merusak angka + **7 nama / 58 baris** belum terpetakan; 27 nama Lorong 2 sengaja), endpoint `/cities` di server, JSON acuan subsidi FLUS. **Susulan 22 Okt**: `ml/train.py` kini menyaring 167 baris mustahil (`harga > Rp 100 jt/m²` atau `luas_m2 < 10`) → yang dilatih **64.483**; `metrics.json` di atas masih angka training 20 Okt dan akan bergeser setelah training berikutnya.

- **P4:** bila sumber Rute A tersedia atau Rute C sudah disetujui, proses batch data nasional secara bertahap: manifest provenance, normalisasi provinsi/kota, deduplikasi, validasi kualitas, retrain, dan evaluasi per-provinsi/per-kota. Jika tidak, pertahankan baseline 7 kota dan dokumentasikan keterbatasannya. Dokumentasikan cara retrain manual (admin ubah data → `train.py`).
- **P2:** bila batch nasional lolos validasi, migrasi `properti.provinsi`, backfill tujuh kota, dan uji seed/API/rollback; sediakan master wilayah untuk form provinsi→kota. Tidak menjalankan migrasi ini bila jalur ekspansi belum disetujui.
- **P3:** Profile: preview card (foto, nama, email disamarkan) → halaman info pribadi; Akun & Keamanan (ubah kata sandi, sesi/perangkat aktif). Integrasikan dropdown provinsi→kota hanya setelah master wilayah dan model kota baru siap.
- **P1:** halaman Panduan Pengguna + tombol Unduh APK di landing + build & hosting APK (koordinasi P3 untuk APK kandidat).
- **P2:** Infra: dokumentasi `adb reverse` :8080/:8081; regresi CORS & konektivitas Android; (opsional) deploy/tunnel cloud + web (lihat `docs/DEPLOY-VPS.md` — VPS NAT + PM2).
- **Kriteria selesai:** metrik model v2 dan laporan per-region untuk wilayah yang lolos, ~~atau baseline 7 kota beserta keterbatasan tercatat~~ (cabang itu sudah tak berlaku — ekspansi nasional dieksekusi; yang dijaga adalah **R² 0,4915 / akurasi 86,47 %** + laporan per-region); halaman Profile inti selesai.

## Minggu 14 — Polish, uji end-to-end, dokumen final

- **P4:** uji end-to-end (login → prediksi → riwayat → admin melihat) + maintenance bug log.
- **P3:** Profile: Privasi & Data (hapus semua riwayat, unduh data saya); halaman statis (Preferensi, Bantuan/FAQ, Legal, Tentang + atribusi dataset); Logout; polish + `flutter analyze`/test hijau; build APK kandidat.
- **P1:** update Proposal final (peran §1.2/§8.2, status §11, fitur perbandingan & landing) + wireframe v3 final + README cara menjalankan (seed → train → cloud → web → mobile).
- **P2:** buffer perbaikan bug + dukungan integrasi.
- **Kriteria selesai:** alur E2E lolos satu putaran penuh tanpa blocker.

## Minggu 15 — Hardening, QA final, materi demo

- **P4:** **QA final (sesuai jadwal proposal)** + laporan QA final (bug log ditutup); uji non-fungsional ulang.
- **P3:** bug fix dari QA + build **APK final** (untuk landing & demo).
- **P1:** materi & skenario demo CP-4; atribusi & lisensi dataset (RPP §10); logbook; finalisasi dokumen.
- **P2:** hardening backend + cek konfigurasi env produksi + backup DB; dukungan demo.
- **Kriteria selesai:** **freeze kandidat rilis** — tidak ada fitur baru setelah minggu ini.

## Minggu 16 — Demo Day CP-4

- Semua: demo end-to-end di device (`adb reverse` :8080 & :8081), presentasi.
- Peran saat demo: P1 memandu + dokumen · P2 jaga backend · P3 pegang device · P4 jawab QA/ML.
- Cadangan: rekaman video demo, APK terpasang, skenario offline (cache riwayat).

---

## Titik serah-terima (handoff)

| Kapan | Dari → Ke | Yang diserahkan |
|-------|-----------|-----------------|
| Akhir Mg 6 | P2 → P3 | Kontrak endpoint auth (register/login) beku, backend bisa dipanggil |
| Akhir Mg 7 | P2 → P3 | Auth lengkap (refresh/logout/guard) — integrasi penuh mobile |
| Akhir Mg 7 | P4 → P3 | Blok `perbandingan` beku (kontrak response) |
| Mg 9 | P2 → P1 | `/stats` + guard admin untuk dashboard |
| Mg 13 | P3 → P1 | APK kandidat untuk hosting di landing |
| Mg 15 | P4 → Semua | Laporan QA final; hanya bug fix setelahnya |

## Rutinitas tiap minggu (semua anggota)

- 1 commit minimum per anggota/minggu; branch `feat/*` → PR → merge `main` (buildable).
- Update status kartu di papan (Trello/Workel) + **logbook** (P1).
- Demo internal 15 menit di akhir minggu (P1 memandu) — fokus jalur kritis.

## Buffer & risiko

- Buffer terbesar di Mg 12 (pasca-interim) & Mg 14–15 (pasca-E2E); jalur kritis tidak boleh lesu > 1 minggu tanpa eskalasi.
- Reuse-detection bug → uji eksplisit di Mg 10 (QA) dan Mg 7 (P2), jangan menumpuk ke akhir.
- ~~Rute A membutuhkan sumber berizin; Rute C bergantung pada keputusan tim/dosen…~~ **Overruled Okt 2026**: Rute C disetujui dan ekspansi nasional sudah dieksekusi (dosen: "seluruh kota, data apa adanya"); kualitas tidak dijaga lewat floor kota, tapi lewat **peringatan cakupan data** di respons `/predict` (~~tier 5 level~~ → dua tingkat `cukup_data` sejak 21 Okt; lihat `dataset/README.md` dan `docs/DISKUSI-PERINGATAN-CAKUPAN-DATA.md`).
- Ekspansi kota (581 lokasi aktif) tidak boleh menggeser jalur kritis auth, riwayat, dan QA; sisa pekerjaan data (batch rumah123 tuntas, deduplikasi, `/cities`, pembersihan nama di `seed.py`) dikerjakan paralel tanpa memblokir jalur kritis. ~~dropdown mobile + tier di UI~~ **selesai**: form sudah pakai 515 kab/kota + peringatan satu kalimat, dan angka galat per wilayah sengaja tidak ditampilkan ke user (§8 dokumen itu).
- `adb` tidak ada di PATH mesin ini → siapkan emulator/rekaman demo sejak Mg 13; jangan menunggu Demo Day.
- Perubahan permintaan dosen → masukkan hanya lewat jalur kritis (auth/riwayat) agar tidak menggeser CP.

---

## Tambahan pasca-arahan dosen (29 Okt 2026)

Permintaan baru yang **wajib**: **dokumentasi model di web** (read-only) — alasan pemilihan Random
Forest + perbandingan dengan model lain, jejak praproses, dan visualisasi. Ini **di luar** tabel
minggu di atas, jadi penempatannya perlu disepakati PM. Usulan urutan yang tidak menggeser jalur
kritis auth/riwayat:

| Urutan | Pekerjaan | Pemilik | Bergantung pada |
|---|---|---|---|
| 1 | `ml/perbandingan.py` → `perbandingan_model.json` | P4 | — (dijalankan di laptop, bukan VPS) |
| 2 | `ml/laporan.py` → tabel praproses + SVG + provenance | P4 | 1 |
| 3 | Rute `/dokumentasi` + halaman web | P1/P2 | 2 |
| 4 | Deploy kode cloud terbaru + `cakupan_wilayah.json` | P2 | persetujuan PM |
| 5 | QA halaman: tanpa impor ML, hash = berkas server, spanduk kesegaran data | P3/P4 | 3, 4 |

Batas yang tidak boleh dilanggar: **web tidak melatih/memproses**; `web/requirements.txt` tetap
`flask` + `flask-cors`. Rincian + fakta VPS terverifikasi: `docs/RENCANA-DOKUMENTASI-MODEL-DI-WEB.md`.

Catatan jadwal: arahan ini menambah beban P4/P1 di minggu berjalan. Bila perlu, geser satu item
non-kritis (pembersihan nama di `seed.py`) ke setelah CP-3 — **jangan** menggeser QA final Mg 15.

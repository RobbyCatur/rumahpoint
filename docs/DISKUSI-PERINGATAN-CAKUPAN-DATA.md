# DISKUSI — Batas "Data Latih Terbatas" dan Jumlah Level Peringatan

Status: **keputusan diambil (§5), sudah dieksekusi di branch `feat/ambang-peringatan-wilayah`, dan
sudah diverifikasi (§9).**
Tanggal: 21–22 Okt 2026 · untuk: seluruh tim (A1 mobile, A2 ML+cloud, A3 QA, A4 backend)
Buat tim yang cuma punya satu menit: baca **§0**. Rinciannya: yang dikerjakan di §7, bukti jalannya
di §9, dan yang masih butuh keputusan tim di §10 (pembersihan nama lokasi + wilayah tanpa data).

Ringkasan untuk yang buru-buru:
1. Jawaban "kenapa warning cuma 1 level": backend sudah mengirim 5 level, tapi UI mobile tidak
   pernah membacanya — UI memakai bendera beku di file asset.
2. Jumlah baris per wilayah **ternyata** pengendali akurasi (bukti kausal, §3): galat khas turun
   dari ~1,9× jadi ~1,45× saat kepadatan naik 5 → 200 baris/wilayah.
3. Tapi kurvanya mulus dan sudah melandai sejak n≈100 — **tidak ada tebing di 150**. Jadi 150 layak
   jadi target pengumpulan data, bukan jadi dasar klaim akurasi ke user.
4. **Keputusan**: bentuk akhir 3 tingkat (n<25 / 25–99 / ≥100), tapi yang dikirim ke user dulu
   hanyalah 2 tingkat — `n≥100` aman, `n<100` diberi peringatan — dengan kalimat umum, tanpa
   menyebut jumlah dataset. Garis "aman" di 100 tidak berubah saat tingkat ketiga nanti ditambahkan.
5. Temuan di luar pertanyaan: aplikasi masih memamerkan R²=0,85 ke user padahal model kini R²=0,49
   (§6), dan tim sepakat angka itu **diperbarui ke hasil model terkini**.

## 0. Buat tim: yang berubah dan apa yang harus kalian lakukan

Sudah di branch `feat/ambang-peringatan-wilayah` — lihat §9 untuk status commit/PR. Enam hal yang
terasa berubah:

| | Sebelum | Sekarang |
|---|---|---|
| Batas "aman" | ±n≥80–100, beku (203 wilayah) | **n≥100**, dibangun dari model (**118** wilayah) |
| Level peringatan di UI | 1 level, tapi backend kirim 5 | **2 level**: aman / peringatan satu kalimat |
| Isi `peringatan` | "warning ringan", "warning level 4" | "Model belum punya cukup data untuk wilayah ini — estimasi bisa kurang akurat." |
| Klaim akurasi di FAQ/Disclaimer/landing | R² 0,85 · 93,3 % · "7 kota" | R² 0,49 · 86,5 % · 403 kabupaten/kota |
| Akurasi sebenarnya di satu prediksi | tidak pernah diukur | **≤1,18× untuk setengah kasus, ≤2,06× untuk 9 dari 10** (§11.2) |
| Baris sampah di data latih | ikut melatih, ikut mengukur MAE | **167 baris (0,26 %) disaring di `ml/train.py`** — tapi DB-nya belum (§12) |

**Yang harus dilakukan tiap orang:**

1. **A2 / siapa pun yang training**: sesudah `python ml/train.py`, jalankan
   `python ml/build_wilayah.py`. Tanpa langkah ini, bendera `didukung` di form tidak ikut model.
   Harganya nol — skrip itu tidak melatih apa pun, hanya membaca `meta.json` lalu menulis dua file
   JSON (§5a). Tambahkan `--cek` kalau mau lihat ringkasannya tanpa menulis.
2. **Deploy**: `cloud_ml/model/cakupan_wilayah.json` harus ikut ter-upload bersama `meta.json` dan
   `*.joblib`. Kalau hilang, API diam-diam jatuh ke nama mentah dan bisa berbeda pendapat dengan
   form (§9).
3. **A1 mobile**: tidak ada API baru yang harus dibaca. Bendera form tetap dari asset. Kalau
   `cukup_data`/`peringatan` dari `/predict` mau dipakai, keduanya sudah ada — tapi jangan tambahkan
   angka galat per wilayah ke UI (§8).
4. **A3 QA**: angka yang dikunci test sudah berubah. `wilayah_service_test.dart` kini 118;
   kalau training berikutnya menggeser sebaran data, jalankan ulang generator lalu sesuaikan —
   itu urutan yang benar, bukan regresi.
5. **A4 backend/DB**: yang butuh kalian (§10) terutama **158 entitas menampung dua ejaan**
   (`Sidoarjo` + `Kabupaten Sidoarjo`). Dampaknya sudah kuukur: **15 dari 118 wilayah "aman" hari ini
   baru lolos garis 100 karena dua ejaan dijumlahkan**, padahal model memperlakukan keduanya sebagai
   **dua kategori terpisah** — Kabupaten Cilacap misalnya punya 146 baris gabungan tapi kategori
   terbesarnya cuma 77 (§5b). Perbaikannya di `database/seed.py` dan **tidak butuh data baru**.
   Laporan generator soal "nama tidak ada di daftar 515" sudah dipisah: **27 nama = Lorong 2 (940 baris,
   memang sengaja, bukan bug)** dan hanya **7 nama = 58 baris yang sisa** (`Daerah Istimewa Yogyakarta`
   45 di antaranya). Perbaikannya di `database/seed.py`, bukan di hilir.
6. **Semua orang — §11 itu jawaban "seakurat apa sih?" versi terukur.** Angka agregat (R² 0,49 ·
   klasifikasi 86,5 %) sudah kutebus ulang pada model yang sekarang melayani user dan cocok dengan
   `ml/metrics.json`. Yang lebih berguna untuk diucapkan: **setengah prediksi meleset ≤1,18×, 9 dari 10
   ≤2,06×, dan 4,45 % baris meleset >3×** (ekor dari data rusak, ada harga Rp 11,1 triliun di dataset).
   Satu hal yang menurutku harus kita putuskan bersama: **rentang ±25 % yang tampil di layar cuma menutupi
   62 % harga asli** — angkanya di-`hardcode`, bukan hasil estimasi ketidakpastian (§11.5).
7. **A2 + semua orang — ada dua temuan baru yang lebih rusak daripada ekor harga (§13).** Pertama,
   `usia_bangunan` menyimpan **tahun (3.117 baris) dan umur (1.669 baris) sekaligus**, dan 92,9 % baris
   latih sebenarnya membawa angka **2010** hasil imputasi — sementara aplikasi hanya pernah mengirim 0
   atau 10. Memperbaiki satuannya **tidak** menaikkan metrik agregat, tapi menggeser angka yang diterima
   user ±20 % dan membuat "Bekas" lebih mahal dari "Baru" di Surabaya — jadi ini keputusan produk, bukan
   bug sekali tambal. Kedua, `jumlah_kamar`/`jumlah_kamar_mandi`/`luas_bangunan` juga berisi placeholder
   (maks 405 juta / 934 juta / 9,8 miliar) dan **model ter-deploy sudah bercabang tepat di nilai itu**.
   Belum ada yang kusentuh; yang sudah cuma aturan ekor harga di §12.

## 1. Ada TIGA definisi "warning" dan tidak saling cocok

| Tempat | Aturan | Cakupan |
|---|---|---|
| `ml/train.py:36-46` → `meta.json:city_tiers` | 5 tier: ≥150 / ≥100 / ≥50 / ≥10 / <10 | 595 entitas (88 di tier 1) |
| `cloud_ml/app.py:16-17` dan `:64-71` | mengirim `tier` + `peringatan` ("warning ringan", "warning level 2", dst.) | sudah dikirim di `/predict`, tidak dipakai siapa pun |
| `mobile/assets/data/wilayah.json` → bendera `didukung` | **boolean**, 203 dari 515 entitas | inilah yang dibaca UI |

Fakta penting: **mobile tidak pernah membaca `tier`/`peringatan` dari API** — tidak ada satu pun
kemiripan kata `tier` di seluruh `mobile/lib`. Jadi pertanyaanmu "kok cuma 1 level" terjawab:
UI disambungkan ke bendera beku, bukan ke model.

Batas bendera itu juga bukan 150. Setelah nama di `wilayah.json` dipasang ke jumlah baris di
`meta.json:city_tiers`: yang `didukung=true` punya n dari 10 sampai 2.000 (median ±199), dan yang
`didukung=false` masih ada yang bern n=78 — potongannya berada di sekitar n≈80–100. Catatan
metodologi: pencocokan nama ini longgar ("Bogor" bisa Kota atau Kabupaten Bogor), jadi angka ini
bukti arah, bukan dasar keputusan. Yang pasti: **tiap kali dataset bertambah dan model dilatih
ulang, bendera di aplikasi sudah basi.**

Inkonsistensi teks (berdiri sendiri, tidak menunggu keputusan level):
- `wilayah_field.dart:366` tooltip: "Data latih terbatas"
- `wilayah_field.dart:408` catatan form: "Data latih terbatas di wilayah ini — estimasi bisa kurang akurat."
- `result_screen.dart:147` layar hasil: "Wilayah ini belum tercakup data latih — estimasi bersifat generalisasi…"

"Terbatas" (ada data, sedikit) dan "belum tercakup" (tidak ada data) adalah dua klaim berbeda untuk
satu flag. Untuk kota dengan n=40, salah satunya pasti bohong.

## 2. Bukti observasional — dan mengapa ia MENYESATKAN

Diambil dari `ml/metrics.json:regression_by_city` (259 entitas training produksi); galat rupiah
dinormalkan ke median harga kota itu (MAE rupiah tidak bisa dibandingkan antar kota karena kota
murah otomatis berkesalahan kecil).

| Tier | Aturan | n kota | rentang n | median galat relatif | median R² |
|---|---|---|---|---|---|
| 1 | n≥150 | 22 | 152–418 | 51 % | 0,54 |
| 2 | 100≤n<150 | 8 | 100–135 | **74 %** | 0,55 |
| 3 | 50≤n<100 | 30 | 51–99 | 56 % | 0,49 |
| 4 | 10≤n<50 | 120 | 10–49 | 54 % | 0,57 |
| 5 | n<10 | 79 | 5–9 | 58 % | **0,27** |

Sekilas terbaca: galat datar dari tier 1 sampai 4, dan korelasi peringkat n vs R² hanya 0,125 —
sehingga saya sempat menyimpulkan "n bukan penanda akurasi". **Kesimpulan itu salah**, dan §3
mematahkannya. Penyebabnya: (a) membandingkan antar-kota mencampurkan kepadatan dengan karakter
pasar tiap kota, dan (b) test-set per kota di tier 4–5 cuma 1–2 baris, jadi medannya lebih banyak
bising daripada informasi. Angka tabel ini tetap berguna untuk melihat sebaran, tidak untuk
menentukan batas.

## 3. Kurva belajar (eksperimen kausal) — hasil utama

Rancangan (skrip `tmp/kurva_belajar.py`, data mentah `tmp/kurva_belajar.json`):
- 36 wilayah dengan n≥400 jadi kolam fokus; 20 % barisnya ditahan jadi test-set dan tidak pernah
  ikut latih maupun ikut jadi pengisi.
- **Total baris latih persis 9.000 di SETIAP konfigurasi.** Yang berubah hanya berapa baris per
  wilayah fokus (N = 5, 10, 25, 50, 100, 150, 200); sisanya diisi baris dari 559 wilayah non-fokus
  (maks 45 baris/wilayah). Jadi pergerakan error adalah efek kepadatan wilayah, bukan efek besar dataset.
- Model sama seperti produksi: RandomForest 300 pohon, fitur numerik + one-hot lokasi, target log10 harga.
- 3 benih per tingkat; angka di bawah adalah median. "Faktor galat khas" = 10^MAElog, dibaca sebagai
  pengali harga (1,45× = estimasi biasanya meleset hingga sekitar 1,5 kali harga sebenarnya).

| Baris per wilayah (N) | R² log10 | MAE log10 | galat relatif | akurasi Murah/Mahal | faktor galat khas | Δ faktor vs tingkat sebelumnya |
|---|---|---|---|---|---|---|
| 5 | 0,31 | 0,288 | 86 % | 0,765 | **1,94×** | — |
| 10 | 0,19 | 0,281 | 79 % | 0,775 | 1,91× | −1,5 % |
| 25 | 0,30 | 0,237 | 74 % | 0,809 | 1,72× | **−10 %** |
| 50 | 0,38 | 0,212 | 71 % | 0,820 | 1,63× | −5 % |
| 100 | 0,43 | 0,181 | 68 % | 0,835 | 1,52× | **−7 %** |
| 150 | 0,48 | 0,173 | 67 % | 0,846 | 1,49× | −2 % |
| 200 | 0,50 | 0,161 | 60 % | 0,852 | 1,45× | −3 % |
| *produksi, 64.650 baris* | *0,49* | *0,159* | — | *0,865* | *1,44×* | — |

Empat bacaan:
1. **Kepadatan wilayah adalah penyebab nyata.** Galat khas membaik dari ~1,9× ke ~1,45× ketika n
   dinaikkan 5 → 200 dengan total data dikunci. Ini membatalkan simpulan §2.
2. **Tidak ada tebing di 150.** Lompatan terbesar justru di 10→25 (−10 %) dan 50→100 (−7 %).
   Setelah n=100 kurvanya landai: 100→150 cuma −2 %. Garis 150 tidak menandai perubahan apa pun.
3. **Yang benar-benar bermasalah adalah n < 25.** Di sana estimasi masih meleset ~1,7–1,9 kali, dan
   R² antar-benih sangat tidak stabil (0,10–0,35 pada N=25) — model belum "mengenal" wilayah itu.
   Ini kandidat batas peringatan yang paling bisa dipertanggungjawabkan.
4. **Klasifikasi ikut memburuk** (0,765 di n=5 vs 0,852 di n=200), jadi warning tidak hanya soal
   angka rupiah tapi juga label Murah/Mahal.

Keterbatasan yang harus disebut ke dosen:
- Eksperimen mengunci 9.000 baris; kualitas absolutnya sengaja lebih rendah dari produksi. Jangan
  mengutip "60 %" sebagai akurasi aplikasi — yang berarti adalah **selisih antar tingkat**.
- Kolam fokus hanya 36 wilayah besar; karakter wilayah terpencil belum terwakili.
- Skenario n=0 (wilayah yang sama sekali tidak dikenal model) belum diuji — padahal itu yang
  ditanyakan butir 5.
- Run pertama (batas pengisi 20 baris/wilayah) menghasilkan total hanya 6.897 baris pada N=5, jadi
  kepadatan dan besar dataset masih tercampur. Run itu **dibuang**; angka di atas adalah run kedua
  dengan total 9.000 di semua tingkat.

## 4. Opsi keputusan, sekarang dengan bukti

| Opsi | Isi | Kelebihan | Risiko |
|---|---|---|---|
| **A** | **2 level, potong di n<25**, angka dari tier model | sesuai kurva (di bawah 25 galat khas ≥1,7×); sederhana; satu sumber kebenaran | perlu sambungkan mobile ke `tier` di respons `/predict` |
| A′ | 3 level: n<25 / 25–99 / ≥100 | bisa menjelaskan wilayah menengah | jarak 100 vs 150 cuma 2 % — mudah dipertanyakan "apa bedanya" |
| B | tetap 1 level, sumber dari model + kalimat "cakupan" | pekerjaan terkecil | menyamakan n=30 dengan n=200, padahal bedanya 1,65× vs 1,45× |
| C | pakai 5 level yang sudah dikirim API | tidak ubah backend | **presisi palsu**: kurva mulus, dan tier 2 (100–150) terukur sama baiknya dengan tier 1 |
| D | tunda | tidak ada risiko salah langkah | teks saling bertentangan & flag basi tetap ada |

Rekomendasi saya: **A**. Kalau tim merasa 2 level terlalu kasar untuk laporan, A′ masih bisa
dipertahankan selama potongannya di 25 dan 100 (bukan 150). Yang tidak boleh: opsi C, karena
lima label menyiratkan perbedaan yang datanya tidak menunjukkan.

Tentang angka 150: jangan dibuang, tapi pindahkan perannya. Ia cocok jadi **target pengumpulan
data** (dan itu berarti menambah baris ke wilayah 25–100 lebih berguna daripada mengejar wilayah
yang sudah di atas 100), bukan jadi dasar peringatan akurasi ke user.

**Keputusan 21 Okt: bentuk akhir A′ (3 tingkat), dikirim lebih dulu sebagai 2 tingkat dengan garis
"aman" di n≥100 — lihat §5.**

## 5. Keputusan (21 Okt) dan yang masih terbuka

**Sudah diputuskan:**

1. **Bentuk akhir = 3 tingkat**: `n<25` / `25–99` / `≥100`. Garis 150 dilepas sebagai penanda
   akurasi dan dipindahkan jadi target pengumpulan data (§4).
2. **Yang dikirim ke user baru 2 tingkat** — `n≥100` = aman, `n<100` = peringatan. Tingkat ketiga
   (memisahkan `n<25` dari `25–99`) ditunda sampai UI-nya siap, tanpa menggeser garis "aman".
   Ini pilihan yang konsisten dengan §3: lompatan besar terakhir pada kurva terjadi justru di
   50→100 (−7 %), jadi memotong di 100 memakai bukti yang sama dengan memotong di 25.
3. **Kalimat peringatan tetap umum** — tidak mencantumkan jumlah dataset ("Data latih terbatas di
   wilayah ini — estimasi bisa kurang akurat"), bukan "wilayah ini baru punya 18 contoh data".
   Satu kata yang **harus** dibetulkan: `result_screen.dart:147` menulis "Wilayah ini **belum
   tercakup** data latih". Dengan aturan baru itu bohong untuk kota ber-n=40 dan untuk 243 entitas
   tier 5 yang punya data sedikit tapi bukan nol. Usulan pengganti yang tetap netral untuk dua
   kasus ("sedikit" dan "nol sama sekali"): "Model belum punya cukup data untuk wilayah ini —
   estimasi bisa kurang akurat."
4. **Angka akurasi di FAQ dan Disclaimer diperbarui ke model terkini** (§6): R² 0,4915 dan
   klasifikasi 0,8647, cakupan 595 lokasi — bukan 0,85 / 93,3 % / "7 kota".

**Masih terbuka:** wilayah yang benar-benar tanpa data (116 entitas di `cakupan_514.csv` bertanda
"-"): tetap boleh prediksi dengan peringatan yang sama, atau ditolak dengan penjelasan.

### 5a. Soal biaya: membangun ulang bendera dari model tidak menambah beban apa pun

Kekhawatiran bahwa opsi "bendera dibangun ulang otomatis dari `meta.json` tiap training" akan
"memberatkan laptop/server untuk melatih data sebanyak itu" bertumpu pada salah baca: **opsi itu
tidak melatih apa-apa.** Rinciannya:

- `ml/train.py` **sudah** menghitung `city_tiers` — hasil `value_counts()` atas kolom lokasi, satu
  loop singkat di akhir training yang sudah berjalan sekarang (`train.py:195`). Ia ditulis ke
  `meta.json` (77 KB, 595 entri). Tidak ada training tambahan, tidak ada data tambahan.
- Yang bertambah hanya satu langkah kecil sesudahnya: ambil 515 nama di `wilayah.json` (40 KB),
  tonton ke dict `city_tiers`, tulis `didukung: n>=100`, simpan file. Orde **milidetik**, jauh di
  bawah satu kali `train.py` yang hari ini sudah jalan.
- Sisi server produksi ikut tidak berubah. `cloud_ml/app.py:64-71` membaca `tier` dari dict yang
  sudah dimuat di memori ketika app start — pencarian O(1), bukan hitung ulang. Response `/predict`
  pun **sudah** mengirim `tier` dan `peringatan` hari ini; kalau mobile tinggal membacanya, biaya
  jaringannya nol tambahan (payload tidak berubah ukuran).
- `wilayah.json` adalah asset yang dibundel di dalam aplikasi, jadi ia tidak pernah dihitung di VPS.
  Yang memberatkan server justru kalau kita membuat API menghitung sesuatu baru setiap request —
  dan itu tidak kita lakukan.

Satu-satunya pekerjaan nyata bukan komputasi, tapi **pencocokan nama**: lokasi di DB/model
("Kab. Bogor", "Jak. Utara") harus disamakan dengan nama entitas di `wilayah.json` (`ml/train.py`
sudah menyimpan `city_slugs`, itu titik awal yang benar). Ini risiko salah tempel label, bukan
risiko beban mesin — dan karena itu §1 menyarankan pencocokan diuji, bukan dipercaya begitu saja.

Catatan implementasi yang perlu diingat A1: `mobile/test/.../wilayah_service_test.dart:141` mengunci
angka 203. Setelah bendera diambil dari model dan garis dipindah ke 100, jumlah `didukung=true`
berubah dan test itu ikut diubah — itu konsekuensi yang benar, bukan regresi.

### 5b. Konsekuensi yang belum kita bicarakan: daftar "aman" menyusut drastis

Aku jalankan aturan barunya ke data sekarang (pencocokan nama, dengan dua tingkat kerapatan
normalisasi supaya rentangnya jujur):

| | sekarang (`didukung=true`) | aturan `n≥100` |
|---|---|---|
| wilayah berstatus aman | 203 dari 515 | **±91–110 dari 515** |
| yang sekarang "aman" padahal n<100 | — | **112** (terendah n=7: Pematang Siantar) |
| entitas `wilayah.json` yang dikenali nama model | 372–402 dari 515 | |

Artinya: **hari ini aplikasi mengklaim "aman" untuk ±112 wilayah yang datanya cuma 7–99 baris**,
dan kalau kita jujur sesuai bukti, sekitar **80 % daftar wilayah akan menampilkan peringatan**.
Itu bukan kesalahan hitung — itu konsekuensi dari garis 100 yang kita pilih.

Angka resminya, setelah aturan itu dijalankan lewat generator (§7): **118 dari 515** entitas jadi
berstatus aman, **403** entitas dikenali oleh nama di data latih, **86** wilayah kehilangan status
aman dan **1** mendapatkannya (Banyu Asin, n=117). Tim memilih tetap di 100 (opsi 1 di bawah),
jadi angka ini yang akan dilihat pengguna. Yang perlu tim putuskan selanjutnya:

1. **Perbolehkan** tampilnya peringatan selebar itu (jujur, tapi terasa "buruk" di UI) ← **dipilih**,
   atau
2. Turunkan batas sementara ke angka yang hari ini sudah tercapai (mis. 50) sambil **menyebut
   alasannya di laporan**, atau
3. Tetap 100 dan kejar datanya. Untuk menaikkan seluruh wilayah 25–99 ke atas garis 100 dibutuhkan
   **±6.967 baris** (58 wilayah di 50–99, 83 wilayah di 25–49). Bandingkan dengan 64.650 baris yang
   sudah ada — tambahnya sekitar 11 % dataset, dan itu jalur yang paling memperbaiki aplikasi.
   Perluasan ke wilayah di bawah 25 jauh lebih mahal per wilayahnya.
   *(Koreksi setelah generator jalan: angka itu dihitung per **nama mentah**. Kalau dihitung per
   entitas `wilayah.json` — ejaan ganda menyatu dan barisnya dijumlahkan — yang dibutuhkan tinggal
   **3.628 baris** untuk 73 entitas. Lihat §10.3.)*

Satu temuan teknis yang muncul saat pencocokan dan sebaiknya tidak dibiarkan: kolom `lokasi` di DB
memakai nama yang tidak konsisten — ada `"Sidoarjo"` **dan** `"Kabupaten Sidoarjo"`, `"Karawang"` dan
`"Kabupaten Karawang"`, bahkan `"Kota Baru"` dan `"Kota Waringin Barat"` (ejaan rusak). Contoh yang
**bukan** ejaan ganda, dan gampang bikin salah paham: `"Bekasi"` (2.000) **dan** `"Kabupaten Bekasi"`
(2.000) keduanya ada di DB dan keduanya **entitas berbeda** (Kota Bekasi vs Kabupaten Bekasi). Jadi
nama telanjang seperti "Bekasi" tidak bisa dipastikan maksudnya yang mana hanya dari namanya. Akibatnya
pencocokan apa pun (asset generator, `city_slugs`, audit) akan selalu longgar **sampai namanya
dibersihkan di `database/seed.py`**, bukan ditambal di hilir. Ini item terpisah dari soal level
peringatan, tapi memengaruhinya — dan ukurannya ada di §5b.

**Koreksi penting setelah cek `dataset/README.md`**: jangan kekalkan mengejar yang salah. Sebagian
nama yang "tidak ketemu" di daftar 515 **memang sengaja tidak akan pernah ketemu** — itu **Lorong 2**
(keputusan tim Okt 2026): kategori area setingkat provinsi ("Bali", "Lampung", "Riau", dst.) ikut
melatih model sebagai satu kategori tetapi tidak masuk pilihan user. Generator sekarang memisahkan
keduanya (sudah kurapikan di `ml/build_wilayah.py`). Dari 34 nama tak terpetakan (998 baris):

- **27 nama = Lorong 2, 940 baris** — cocok dengan nama provinsi di asset. **Bukan bug, tidak perlu
  dibersihkan.** Yang perlu diputuskan malah kebalikannya: apakah 940 baris "area provinsi" ini boleh
  tetap melatih model kalau user tak pernah bisa memilihnya (lihat §10.5).
- **7 nama = 58 baris** — ini yang benar-benar sisa (output `--cek` 22 Okt, dicocokkan manual):
  `Daerah Istimewa Yogyakarta` 45 · `Pasir` 5 · `Madura` 3 · `Kabupaten Pahuwato` 2 · `Pangkajene` 1 ·
  `Papua Selatan` 1 · `Kabupaten Mamuju Utara` 1. Satu-satunya yang besar adalah **DIY (45 baris)** dan
  itu cuma **beda ejaan**: asset menulis provinsinya dengan nama lain, jadi perlu dilihat ejaan mana yang
  dipakai `wilayah.json` sebelum menampanya. Enam sisanya nama lama/area non-induk (`Pasir` → kini Kota
  Balikpapan, `Kabupaten Pahuwato` → pemekaran, `Kabupaten Mamuju Utara` → dimekarkan, `Pangkajene` →
  potongan "Pangkajene Dan Kepulauan", `Papua Selatan` → provinsi baru, `Madura` → area, bukan
  kabupaten) dan masuk akal jadi kandidat **Lorong 1** (peta-ulang ke induk), tapi aku **belum
  memverifikasi** induknya satu per satu — itu pekerjaan A4, dan total barisnya cuma 13 di luar DIY,
  jadi prioritasnya rendah.
  *(Draf awal bagian ini mencantumkan `Pangkalan Kerinci` — nama itu **tidak** ada di output generator.
  Sudah dibuang. Kalau kalian punya salinan lama, pakai yang ini.)*
- Catatan kecil yang jangan sampai menyesatkan: `dataset/README.md` menyebut "Madura" sebagai contoh
  Lorong 2, tapi generator **tidak** menggolongkannya Lorong 2 — penandingnya hanyalah 34 nama provinsi
  yang ada di asset, dan "Madura" bukan nama provinsi. Ia jatuh ke daftar 7 di atas. Perlu dipilih: perluas
  penanda Lorong 2 ke "area setara provinsi/kepulauan", atau pindahkan Madura dari contoh Lorong 2.

Temuan yang **benar-benar** perlu dibereskan bukan dua hal di atas, tapi yang ketiga: **ejaan ganda di
wilayah yang sama**. **158 entitas** menampung lebih dari satu nama (`Sidoarjo` **dan**
`Kabupaten Sidoarjo`, `Banyuasin` **dan** `Kabupaten Banyuasin` (asset menulis entitasnya "Banyu Asin"),
`Karawang` **dan** `Kabupaten Karawang`).

Angkanya sudah kuukur (22 Okt) dan sekarang **dicetak oleh generatornya sendiri** — jalankan
`python ml/build_wilayah.py --cek`, bagian paling bawah laporannya:

| Ukuran | Nilai |
|---|---|
| Entitas terpetakan | 403 — **245** satu ejaan, **158** dua ejaan (tak ada yang tiga) |
| Baris yang duduk di entitas berejaan ganda | **21.169** dari 64.650 (**±33 %**) |
| `aman` memakai **jumlah** dua ejaan (= aturan yang dipakai sekarang) | **118** |
| `aman` bila yang dihitung **satu kategori model terbesar** | **103** |
| Jadi **aman cuma karena dijumlahkan** | **15** |

Ini bukan sekadar kosmetik, dan inilah bagian yang tadi salah kusesalkan: **model tidak pernah melihat
146 baris untuk Kabupaten Cilacap.** `ml/train.py` meng-encode `lokasi` apa adanya dari DB, jadi
`Cilacap` (77) dan `Kabupaten Cilacap` (69) adalah **dua kategori OneHot yang terpisah**. Yang
menentukan kualitas prediksi adalah dukungan per kategori, dan itu **77** — bukan 146. Kurva belajar di
§3 diukur pada satu lokasi sebagai satu kategori, jadi jaminan "n≥100 ⇒ cukup" **tidak berlaku** untuk
15 wilayah ini, walaupun flag-nya menyala aman:

```
Kabupaten Cilacap      146 <- 77 (Cilacap)            + 69 (Kabupaten Cilacap)
Kabupaten Brebes       141 <- 81 (Brebes)             + 60 (Kabupaten Brebes)
Kabupaten Magetan      139 <- 73 (Magetan)            + 66 (Kabupaten Magetan)
Kabupaten Banyuwangi   136 <- 86 (Kabupaten Banyuwangi) + 50 (Banyuwangi)
Kabupaten Ciamis       135 <- 90 (Ciamis)             + 45 (Kabupaten Ciamis)
... 10 lainnya: Bangkalan 130, Ponorogo 127, Lamongan 123, Purbalingga 122, Banyu Asin 117,
   Batang 116, Lumajang 112, Pemalang 112, Minahasa 104, Temanggung 103
```

Kabar baiknya: **perbaikannya tidak butuh satu baris data baru.** Menormalkan ejaan di hulu
(`database/seed.py`) menyatukan dua kategori itu menjadi satu kategori berisi 146 baris, sehingga
klaim "aman" jadi benar **dan** dukungan kategori model naik. Ini satu-satunya kenaikan akurasi yang
gratis yang kita punya sekarang. Lihat §10.2.

Satu **jawaban jujur** yang belum bisa kuberikan: untuk 26 inti nama yang punya **Kota dan Kabupaten**
sekaligus di daftar resmi (Bekasi, Bogor, Bandung, Tangerang, Surabaya, …), nama telanjang **tidak bisa**
dipastikan milik yang mana. Generator sekarang memutuskan "kota lebih dulu", dan di data kita pemisahan
itu justru terjadi rapi (`Bekasi` 2.000 baris → Kota Bekasi; `Kabupaten Bekasi` 2.000 baris → kabupaten;
`Kota Surabaya` tidak ada di DB, `Surabaya` 2.000 → kota). Artinya **tidak ada** tumpang-tindih di 158
entitas ganda itu — tapi kalau ada sumber menulis "Bekasi" yang sebenarnya maksudnya kabupaten, itu
tersalirkan ke Kota Bekasi dan **tidak bisa dibuktikan dari namanya saja**. Yang bisa membuktikan cuma
kolom `sumber` / URL asalnya. Jadi pembersihan nama harus dipakai dua arah: satukan ejaan, dan **cek
arah petanya untuk 26 inti itu** sebelum reseed.

## 6. Temuan di luar pertanyaan: klaim akurasi ke user sudah basi

> **Status 22 Okt: ketiga tempat di bawah sudah diperbaiki** (R² 0,49 / klasifikasi 86,5 %, lihat §7).
> Bagian ini kubiarkan sebagai catatan asal-usul angkanya — jangan dibaca sebagai pekerjaan yang belum
> selesai.

`ml/metrics.json` hasil training terkini: **R² regresi 0,4915**, akurasi klasifikasi **0,8647**,
MAE rupiah Rp 1,83 miliar. Yang **tadinya** ditampilkan aplikasi:
- `faq_screen.dart:16`: "R² sebesar 0,85 dan akurasi klasifikasi 93,3%"
- `disclaimer_screen.dart:90-91`: "R² sebesar 0,85 — artinya sekitar 85% variasi harga dapat dijelaskan…", dan "7 kota"
- `AGENTS.md` juga masih menulis R²=0,85 / akurasi 0,933, dan cakupan 7 kota (DB kini 595 lokasi)

Angka 0,85 itu berasal dari dataset sebelum union diperluas. Ini lebih serius daripada soal jumlah
level: kita memamerkan angka akurasi yang tidak lagi benar ke pengguna dan ke dosen, sementara
sebaran error per wilayah (0,49 di log10) justru bahan diskusi yang lebih jujur.

## 7. Yang sudah dikerjakan (branch `feat/ambang-peringatan-wilayah`)

- **`ml/build_wilayah.py`** (baru). Membangun ulang bendera `didukung` di `wilayah.json` dari
  `meta.json:city_tiers`. Tidak ada training di dalamnya — hanya baca kamus, cocokkan nama, tulis
  boolean. `python ml/build_wilayah.py --cek` mencetak ringkasan tanpa menulis; tanpa `--cek`
  menulis asset. Ia juga melaporkan **tiga** hal yang selama ini tersembunyi: **34 nama di data latih
  yang tidak ada di daftar 515** (998 baris), dan laporan ini sekarang **memisahkan** mana yang memang
  disengaja — **27 nama (940 baris) = nama provinsi, itu Lorong 2** sesuai `dataset/README.md`, bukan
  bug — dari **7 nama (58 baris) yang benar-benar sisa** (lihat §5b); **158 entitas yang menampung lebih
  dari satu ejaan** (mis. `Sidoarjo` dan `Kabupaten Sidoarjo` masuk entitas yang sama, jumlah barisnya
  ikut dicetak); serta — blok paling baru — **15 entitas yang berstatus aman hanya karena ejaannya
  dijumlahkan**, lengkap dengan kategori terbesarnya. Yang terakhir ini temuan yang perlu dibereskan.
- **Aturan ambang**: `AMAN_MIN = 100` ada di `ml/build_wilayah.py` dan dipakai ulang oleh
  `cloud_ml/app.py` (konstanta dengan nama sama). `ml/train.py:city_tier` sekarang menghasilkan
  3 tingkat sesuai keputusan (1 = n≥100, 2 = 25–99, 3 = n<25); angka 150 tinggal sebagai komentar
  target pengumpulan data.
- **`cloud_ml/app.py`**: key `tier` (1–5) diganti `cukup_data` (boolean) + `peringatan` berupa
  kalimat, bukan "warning level 3". Mobile tetap tidak harus membacanya — flag form tetap dari
  asset, jadi tidak ada ketergantungan jaringan baru.
- **`cloud_ml/model/cakupan_wilayah.json`** (baru, ditulis generator). Peta nama entitas asset →
  jumlah baris. API membacanya, bukan `meta.json:city_tiers`, supaya `cukup_data` dari server dan
  bendera `didukung` di form memakai **nama dan angka yang sama**: mobile mengirim "Banyu Asin",
  sedangkan DB menulis "Banyuasin". Tanpa peta ini keduanya bisa berbeda pendapat (terbukti saat
  uji silang: asset bilang aman, API bilang tidak).
- **`mobile/assets/data/wilayah.json`**: dibangun ulang → 515 entitas, 118 `didukung=true`
  (sebelumnya 203). Struktur, urutan, dan koordinat tidak berubah; hanya boolean.
- **Kalimat peringatan disamakan** di form dan layar hasil: "Model belum punya cukup data untuk
  wilayah ini — estimasi bisa kurang akurat." Tooltip picker jadi "Data wilayah ini belum cukup".
  Kata "belum tercakup" hilang dari UI, sehingga tidak lagi bohong untuk wilayah bern 40.
- **Klaim akurasi diperbarui** ke hasil model terkini di `faq_screen.dart`, `disclaimer_screen.dart`
  (dua kartu: model & keterbatasan geografis), dan landing page publik `web/app.py` (403
  kabupaten/kota, 64.650 data latih, R² 0,49, klasifikasi 86,5 %). FAQ dan Disclaimer kini menyebut
  bahwa akurasi berbeda per wilayah — **tanpa menampilkan angka galat per wilayah ke user** (lihat
  §8). `test/wilayah_service_test.dart` mengikuti angka 118. `flutter analyze` bersih, 25 test lulus.

Cara membaca bagian "403 kabupaten/kota": 595 nama lokasi di data latih menyatu menjadi 403 entitas
resmi setelah pencocokan nama; 34 nama lain (998 baris) tidak terpetakan dan tidak dihitung — **27 di
antaranya memang sengaja** (Lorong 2, nama area setingkat provinsi), sisanya 7 nama (58 baris) benar-benar
belum terpetakan (§5b).

## 8. Bukan fitur: kenapa angka galat per wilayah TIDAK ditampilkan

`ml/metrics.json:regression_by_city` memang punya MAE dan R² per kota (259 entitas), jadi godaan
menampilkan "Malang ±1,2×, Riau ±1,5×" itu masuk akal. Tidak kita lakukan sekarang karena tiga
alasan: (a) test-set per kota di tier bawah cuma 1–2 baris, jadi angkanya lebih banyak bising
daripada informasi (kesalahan yang dibatalkan §2); (b) ia adalah klaim akurasi, dan §3 menunjukkan
yang bisa kita pertanggungjawabkan adalah **arah** (wilayah tipis data = galat lebih besar), bukan
tiga angka desimal; (c) begitu angka itu tampil, tim harus menjaganya tetap benar tiap training —
pekerjaan yang tidak berhenti. Kalau suatu saat perlu, bentuk yang jujur adalah interval kasar
("estimasi di wilayah ini umumnya meleset 1,5–2×"), bukan satu angka.

## 9. Verifikasi (semuanya dijalankan, bukan diasumsikan)

| Yang dijalankan | Hasil |
|---|---|
| `python ml/build_wilayah.py` | 595 nama lokasi / 64.650 baris → **403** entitas asset terkenali, **118** aman |
| `/predict` untuk **seluruh 515 entitas** di `wilayah.json` | API: 118 aman · asset: 118 aman · **0 selisih** |
| `flutter analyze` | tidak ada masalah |
| `flutter test` | 25 lulus |
| `/predict` lokasi kosong · field hilang | `400` + `missing: ["lokasi"]` / `["luas_m2"]` |
| `/predict` `"Jak. Utara"` | dinormalisasi → `cukup_data=true` |
| `/predict` nama tak dikenal ("Atlantis") | `200`, `cukup_data=false` + peringatan (tetap bisa prediksi) |
| key `tier` di response | hilang (sudah tidak dipakai siapa pun) |

Cacat yang ditemukan lewat uji silang itu dan sudah ditutup: **API dan form dulu membaca angka dari
dua tempat berbeda**. Asset menyatukan ejaan ganda (DB menulis `"Banyuasin"` 39 **dan**
`"Kabupaten Banyuasin"` 78; entitas di asset namanya `"Banyu Asin"`, n=117), sedangkan
`cloud_ml/app.py` dulu mencari nama mentah di `meta.json`. Hasilnya wilayah Banyu Asin
`didukung=true` di form tapi `cukup_data=false` dari server. Sekarang generator ikut menulis
`cloud_ml/model/cakupan_wilayah.json` (nama **persis seperti yang dikirim mobile** → jumlah baris)
dan API membacanya, jadi keduanya wajib sepakat — itu yang dibuktikan baris kedua tabel di atas.

Satu perilaku lama yang sengaja **tidak** diubah: pencarian namanya peka huruf besar-kecil, jadi
`"jakarta utara"` (huruf kecil semua) dianggap wilayah tak dikenal dan diberi peringatan. Mobile
selalu mengirim nama persis dari asset, jadi ini bukan jalur pengguna; kalau nanti ada input bebas
(mis. dari panel admin atau `/cities`), normalisasi ditambahkan di satu tempat, bukan ditambal dua.

**Status branch**: commit `261a53f` di `feat/ambang-peringatan-wilayah`, sudah di-push. Yang **tidak**
ikut commit karena bukan pekerjaanku: `cloud_ml/model/*.joblib` ( hasil training tim), cadangan
`database/properti.db.bak-*`, `dataset/raw_sources/*`, `tools/`, `cloud_ml/model/city_tiers.json`.
Dokumen ini sendiri tidak ikut commit — `docs/` dan `tmp/` di-gitignore, jadi dia dikirim manual
(WhatsApp) dan tidak akan pernah muncul di repo.

Catatan kecil biar tidak ada yang bingung: angka `tier` di dalam `meta.json` **masih label lama
5 tingkat** (88/30/58/176/243) karena belum ada training ulang sesudah `ml/train.py` diubah. Tidak
ada yang membacanya lagi — generator dan API memakai `n`, bukan `tier`. Label 3 tingkat baru muncul
sendiri di `meta.json` pada training berikutnya.

## 10. Yang masih terbuka (butuh keputusan/kerja tim, bukan aku seorang)

1. **Wilayah tanpa data sama sekali.** 515 − 403 = **112 entitas** tidak punya satu pun baris di
   data latih (di `dataset/cakupan_514.csv` 116 entitas bertanda "-"). Sekarang mereka dapat
   peringatan yang sama dengan wilayah bern=40, padahal dua-duanya klaim berbeda. Pilihannya: tetap
   prediksi + kalimat yang sama (status sekarang), atau kalimat berbeda / ditolak. Ini keputusan
   produk, dan ia menentukan apakah tingkat ketiga nanti perlu dibuat.
2. **Pembersihan nama di `database/seed.py`** — bagi jadi dua, jangan digabung:
   - **Yang merusak angka: 158 entitas menampung dua ejaan** (`Sidoarjo` **dan** `Kabupaten Sidoarjo`
     masuk entitas yang sama, dan barisnya **dijumlahkan**). Selama ini tidak dibersihkan, pencocokan
     apa pun (generator, `city_slugs`, audit) akan selalu longgar. Sudah diukur (§5b): **21.169 baris
     (±33 % dataset)** duduk di entitas berejaan ganda, dan **15 dari 118** bendera "aman" hanya lolos
     garis karena pengjumlahan itu — kategori terbesar model untuk wilayah-wilayah itu masih < 100.
     **Ini yang paling murah: menormalkan ejaan di hulu satu kali → satu kategori penuh, tanpa menambah
     data. Prioritas nomor satu di daftar ini.**
   - **Yang kecil: 7 nama / 58 baris** tak terpetakan yang bukan provinsi (DIY 45 di antaranya — cuma
     beda ejaan). Sisa **27 nama / 940 baris** itu **Lorong 2**, memang sengaja tidak dipetakan,
     **tidak perlu dibersihkan**.
   Satu pemeriksaan yang **wajib** menyertai reseed: untuk **26 inti nama** yang punya Kota **dan**
   Kabupaten sekaligus di daftar resmi (Bekasi, Bogor, Bandung, Tangerang, …), nama telanjang tidak bisa
   dipastikan milik yang mana. Hari ini generator memilih "kota lebih dulu" dan datanya ternyata terpisah
   rapi (tidak ada tumpang-tindih di 158 itu), tapi arah peta tiap sumber harus dicek lewat kolom
   `sumber`/URL asal, bukan lewat namanya.
   Keduanya butuh reseed + training ulang, jadi **harus disetujui bersama** — bukan dikerjakan diam-diam.
3. **Naik ke atas garis 100.** 73 entitas ada di pita 25–99. Menaikkan semuanya lewat garis 100 butuh
   **minimal 3.628 baris** baru (≈6 % dataset; dihitung dari `cakupan_wilayah.json`: Σ(100 − n) untuk
   73 entitas itu). Angka ini lebih murah daripada ±6.967 yang kutulis di §5b — bukan karena datanya
   bertambah, tapi karena §5b menghitung per **nama mentah** sementara ejaan ganda ternyata menyatu
   ke satu entitas (dan ikut dijumlahkan). Setelah nama di DB dibersihkan (poin 2), hitungan ini
   perlu diulang.
4. **Tingkat ketiga (`n<25` vs `25–99`)** kalau UI-nya sudah siap. Garis "aman" tidak bergerak.
   Sebaran hari ini di sisi asset: 118 aman · 73 di 25–99 · 212 di bawah 25.
5. **Nasib 940 baris Lorong 2.** Ini keputusan yang arahnya berlawanan dengan insting "bereskan data":
   27 nama area setingkat provinsi ("Bali", "Lampung", "Riau", dst.) ikut melatih model global, padahal
   user **tidak pernah bisa** memilihnya. Dua pilihan yang sama-sama masuk akal:
   - **Biarkan** (status sekarang) — kontribusi ke model masih bisa dianggap positif, dan tidak ada
     yang berubah di angka. Tapi satu kategori OneHot untuk "area" yang tidak pernah muncul di input
     user itu aneh, dan ia menyedot baris yang tidak terpasang di wilayah mana pun.
   - **Keluarkan dari training** (`build_union.py` menyaring nama yang cocok dengan 34 provinsi) —
     dataset menyusut 940 baris (±1,5 %), `lokasi` jadi sepenuhnya administratif, dan audit menjadi
     lebih mudah dibaca. Konsekuensinya: **metrik berubah** dan harus diumumkan ulang, jadi ini tidak
     bisa dikerjakan sendiri.
   Yang jelas: ini **bukan** bagian dari pekerjaan "bersihin nama" di poin 2, dan kalau kita biarkan
   tanpa keputusan, laporan generator akan terus terlihat seperti ada 34 bug padahal cuma 7.
6. **Artefak model di folder `cloud_ml/model/` tidak sekgrup — dan yang sekarang bukan hasil satu
   training yang sama.** Aku periksa file-nya langsung (22 Okt):

   | Berkas | Umur di disk | Ukuran di disk | Ukuran yang **ter-commit** |
   |---|---|---|---|
   | `price_regression.joblib` | 16 Okt 21:30 | **1.028.207.610 B (±1,0 GB)** | 69.860.250 B (±70 MB) |
   | `kategori_classifier.joblib` | 16 Okt 21:30 | **495.803.826 B (±496 MB)** | 14.515.506 B (±15 MB) |
   | `meta.json` + `ml/metrics.json` + `database/properti.db` | **20 Okt 17:48** | 77 KB / 26 KB | ikut commit |

   Dua hal dari tabel itu:
   - **Jangan pernah `git add -A`.** Versi di disk 1,5 GB dan belum pernah di-commit; kalau masuk ke
     sejarah repo, repo kita ikut membengkak permanen. Commit `0d350a1` sengaja hanya menyentuh 4 berkas
     teks. Kalau memang model besar itu yang kita mau, itu keputusan terpisah (dan LFS-nya perlu
     dicek ulang — `git lfs env` aktif tapi `.gitattributes` tidak ada, jadi model kemungkinan besar
     masuk sebagai blob biasa).
   - **`meta.json` (20 Okt) lebih baru daripada `*.joblib` (16 Okt)** — tapi ini **sudah kutebus dan
     bukan masalah**: kuukur model yang ada di disk terhadap split yang sama (`test_size=0.2`,
     `random_state=42`) dan hasilnya **sama persis** dengan `ml/metrics.json` — R² 0,4915 · MAE log10
     0,1586 · MAE Rp 1.834.644.327 · klasifikasi 0,8647. Jadi joblib di disk **memang** model yang
     menghasilkan metrik terbit; umurnya saja yang tidak sinkron (belum ketahuan kenapa — kemungkinan
     berkas disalin/dipulihkan, bukan ditulis `train.py`). **Yang terbukti dari pemeriksaan itu:**
     kategori `lokasi` yang dikenali model **578**, sementara `meta.json:city_tiers` punya **595** →
     **17 nama buta bagi model** (`Kabupaten Agam`, `Kabupaten Tanggamus`, `Kabupaten Landak`, …).
     Dengan `handle_unknown="ignore"` nama-nama itu tetap diprediksi, hanya **tanpa sinyal lokasi**.
     Dampaknya ke flag nol: 17 nama itu totalnya **20 baris**, tidak ada satu pun yang berpura-pura
     "aman". Tetap perlu diperhatikan: aturannya **`meta.json`, `cakupan_wilayah.json` dan `*.joblib`
     wajib berasal dari satu kali training dan di-upload berempat**, dan kalau nanti setelah reseed
     angkanya tidak cocok lagi, itu baru tanda bahaya sungguhan.

## 11. Akurasi keseluruhan hari ini (terukur ulang 22 Okt, bukan disalin dari tabel)

**Cara mengukur (biar bisa kalian ulangi):** model **yang ada di disk sekarang** kunilai pada split yang
sama dengan `ml/train.py` (`test_size=0.2`, `random_state=42`, sumber `database/properti.db`,
64.650 baris → **12.930 baris uji**). Tidak ada training, tidak ada berkas yang ditulis.
Hasilnya **sama persis** dengan `ml/metrics.json` (R² 0,4915 · MAE log10 0,1586 · MAE Rp 1.834.644.327 ·
klasifikasi 0,8647) — jadi angka terbit memang angka model yang melayani user sekarang.

### 11.1 Angka agregat (yang boleh dikutip ke dokumen/dosen)

| Ukuran | Nilai | Cara baca |
|---|---|---|
| R² regresi (log10) | **0,4915** | ±49 % variasi log-harga nasional terjelaskan |
| Baseline LinearRegression | R² **0,0002** | pembanding: tanpa RandomForest, model garis lurus **tidak** menjelaskan apa pun |
| MAE log10 | **0,1586** | ÷ kali: 10^0,1586 = **1,44×** sebagai rata-rata geometrik |
| RMSE log10 | **0,4473** | jauh lebih besar dari MAE ⇒ **ekor panjang**: ada galat sangat besar yang jarang |
| MAE rupiah | **Rp 1,83 miliar** | jangan dibaca sebagai "selisih khas"; ini 2,5× median harga (lihat 11.3) |
| Akurasi klasifikasi Murah/Mahal | **0,8647** | matriks `[[5748,873],[877,5432]]`; kelas hampir seimbang (6.621 vs 6.309) ⇒ bukan karena menebak mayoritas |

### 11.2 Bentuk galat yang benar-benar dialami user

Angka ini yang paling jujur menggambarkan satu prediksi tunggal:

| Berapa sering | Seberapa meleset |
|---|---|
| setengah (50 %) prediksi | ≤ **1,18×** (≤ 18 %) |
| 8 dari 10 (p75…p80) | ≤ **1,48×** |
| 9 dari 10 | ≤ **2,06×** |
| 1 dari 100 (p99) | ≤ **25×** ← ekor rusak |
| baris dengan galat > 3× | **4,45 %** (575 baris) |
| baris dengan galat > 10× | **1,39 %** (180 baris) |

76 % prediksi meleset ≤1,5×; 89 % ≤2×. Ekor panjang itu berasal dari **dataset**, bukan dari model:
harga tertinggi di data uji **Rp 11,1 triliun**, dan di seluruh DB ada **15 baris di atas Rp 1 triliun**
(p99 DB = Rp 20 miliar) — di antaranya 5 baris bernilai **111.111.111.111.111** dan
**1.111.111.111.111.111** yang jelas nilai placeholder dari sumbernya, bukan harga rumah. Barisnya cuma
sepuluhan, tapi kontribusinya ke MAE rupiah sangat besar. Membersihkan ekor ini terpisah dari soal nama
di §10 dan dampaknya ke MAE rupiah lebih besar daripada menambah kota.

### 11.3 Kenapa "MAE Rp 1,83 miliar" jangan dipakai sebagai janji

Median harga di data uji **Rp 728,5 juta** (p90 Rp 3,3 miliar). MAE Rp 1,83 M = **2,5× median harga**,
dan angkanya didorong rumah mahal di Jakarta — di mana seliseh Rp 2 miliar itu biasa. Untuk user,
bentuk "1,2× sampai 2× dari perkiraan" jauh lebih benar daripada "rata-rata selisih Rp 1,83 M".

### 11.4 Menurut cakupan data — bedanya ada, tapi jangan dilebihkan

| Kelompok wilayah | Baris uji | Galat median | p90 |
|---|---|---|---|
| n≥100 ("aman") | 86 % | **1,17×** | 1,99× |
| n<100 (berperingatan) | 14 % | **1,28×** | 2,60× |

Artinya: peringatan kita **bukan** klaim "di sini salah", tapi "di sini lebih mungkin meleset lebih lebar"
(p90 2,6× vs 2,0×). Sesuai §8, tetap tidak perlu menampilkan angka per wilayah ke user. Tambahan dari §5b:
15 wilayah yang "aman" hanya karena dua ejaan dijumlahkan secara praktik berada di baris kedua tabel ini
(dukungan kategori modelnya < 100), jadi tabel ini juga menggambarkan mereka.

### 11.5 Yang menurutku harus dibicarakan: rentang yang ditampilkan terlalu sempit

`cloud_ml/app.py:82-83` menulis `rentang_bawah = harga*0,75` dan `rentang_atas = harga*1,25` — **angka
hardcode, bukan hasil estimasi ketidakpastian model.** Kuukur cakupan sebenarnya di data uji:

- harga asli jatuh **di dalam** rentang itu hanya **62 %** kasus (wilayah "aman" pun cuma **64 %**)
- supaya **80 %** tertutup: perlu **0,63×–1,60×**
- supaya **90 %** tertutup: perlu **0,48×–2,06×**

Sekarang UI menampilkan pita yang terlihat rapi sementara modelnya meleset lebih lebar — ini jenis
hal yang ditanyakan dosen saat demo, dan lebih baik kita lebarkan (atau tulis sebagai "perkiraan awal,
bukan jaminan") daripada ketahuan. Ini keputusan produk, bukan teknis sepele: **±25 % tidak punya dasar
empiris sama sekali.**

### 11.6 Yang TIDAK terukur dan jangan kita klaim

- Metrik per wilayah: hanya **259** dari 595 nama yang punya ≥5 baris uji; sisanya tidak terukur, dan
  **66** kota ber-R² negatif (di antaranya Depok −5,14 dan Kab. Bogor −0,0 — keduanya justru kota besar).
  R² per kota mengukur kemampuan membedakan rumah **di dalam** satu kota, sementara kekuatan utama model
  ini memang lompatan harga **antar** kota; jangan dibaca sebagai "model gagal di Depok". Median R² per
  kota **0,51**, dan 133 dari 259 kota ≥0,5.
- **Belum ada uji di gawai**: seluruh angka di atas dihitung dari data uji server-side. Alur
  mobile→cloud sudah kuberikan di §9 lewat HTTP, tapi tampilan angkanya di layar belum kulihat di
  perangkat (tidak ada device terpasang saat itu).
- Semua angka ini **akan berubah** setelah reseed + normalisasi ejaan (§10.2) — dan kemungkinan naik,
  karena 158 kategori yang sekarang terbelah jadi menyatu.

## 12. Membersihkan ekor harga (22 Okt) — dan dua hal yang lebih rusak daripada yang kucari

Atas permintaan "bersihkan ekor harga dulu", aku ukur dulu bentuk ekornya, baru menentukan batas.
Hasilnya ada tiga, dan cuma satu yang tentang harga.

### 12.1 Dua kelas baris mustahil, bukan satu

Cara melihatnya bukan `harga` besar, tapi **harga per m²** — itu yang memisahkan iklan nyata dari
sisa scraping. Persentil DB (64.650 baris): p50 Rp 6,93 jt/m², p90 Rp 21,1 jt/m², p99 Rp 52 jt/m²,
p99,9 **Rp 1,46 miliar/m²**. Tanah paling murah masuk akal di Indonesia pun tidak melewati
Rp 100 jt/m² secara massif, jadi di atas itu yang tersisa cuma sampah.

| Kelas | Baris | Contoh |
|---|---|---|
| Harga per m² > Rp 1 miliar | 77 | `111111111111111` (Semarang, 4×), `111111111111111`, `999999999999`; Kab. Deli Serdang Rp 3,3 T/240 m²; Kab. Malang Rp 1,325 T/98 m²; Tangerang Selatan Rp 965 M/54 m² |
| `luas_m2 < 10` | 39 | CSV aslinya menulis `luas_m2='1.0'` sementara `luas_bangunan='700.0'` — kolom luas tanah yang gagal parsing, hampir semuanya 99.co dan rumah123 |

Aturan yang kupakai: **buang baris bila `harga/luas_m2 > 1e8` ATAU `luas_m2 < 10`** → **167 baris
(0,26 % dataset)**. Cek yang kemungkinan jadi keberatan: **tidak ada satu pun wilayah yang jatuh dari
garis 100** — kucoba semua kandidat (15, 77, 99, 167, sampai 741 baris dengan ambang Rp 50 jt/m²) dan
jumlah wilayah "aman" tetap **118**. Harga maksimum dataset turun dari Rp 1,1 kuadriliun jadi
Rp 450 miliar.

### 12.2 Aturan dipasang di `ml/train.py`, bukan di `database/seed.py`

Alasannya bukan malas: `load_and_clean()` adalah satu-satunya gerbang yang dilewati SEMUA baris —
CSV union, DB, dan entri yang nanti ditambah lewat panel admin. Kalau aturannya di `seed.py`, baris
sampah yang di-INSERT dari web lolos lagi. Bonusnya aturan ini berlaku tanpa reseed (yang masih
menimpa entri `manual-web`). Konsekuensinya: **DB masih menyimpan 167 baris itu** sampai ada reseed
atau satu `DELETE` manual — lihat BACKLOG.

### 12.3 Jujur soal hasilnya: ini memperbaiki penggaris, bukan model

Cara mengukur yang kelihatan gampang tapi salah: buang baris sulit lalu ukur — MAE otomatis turun
karena barisnya hilang dari set uji, bukan karena modelnya membaik. Aku pakai **satu set uji tetap**
(split kontrol `random_state=42`, 12.930 baris) dan tiap lengan hanya boleh membuang baris dari sisi
**latih**:

| Lengan | Dibuang dari latih | MAE semua uji | MAE 12.894 uji wajar | R²(rupiah) wajar | galat >3× |
|---|---|---|---|---|---|
| A sekarang | 0 | Rp 1.834.644.327 | Rp 595.509.546 | 0,690 | 4,27 % |
| B `harga > Rp 1 T` (rencana awal) | 13 | Rp 1.827.045.479 | Rp 589.427.924 | 0,701 | 4,30 % |
| D `>1e9/m²` atau tanah `<10` | 73 | Rp 1.827.764.105 | Rp 577.766.862 | 0,712 | 4,16 % |
| E `>1e8/m²` atau tanah `<10` (dipakai) | 131 | Rp 1.828.987.979 | Rp 578.466.571 | 0,708 | 4,09 % |

Bacaannya: **bentuk galat user tidak berubah** (median tetap 1,18×, p90 tetap 2,0×), MAE pada baris
wajar turun **2,9 %**, R² wajar naik 0,690 → 0,708. Yang berubah drastis cuma angka kepala: **dua
pertiga dari "MAE Rp 1,83 miliar" adalah 36 baris mustahil di set uji.** Begitu ekornya dibuang dari
hulu (reseed, lalu `train.py`), MAE yang dilaporkan jadi **±Rp 0,62 miliar** — dan angka itu harus
ditulis ulang di README/AGENTS/`metrics.json`. Bukan kemajuan model; penggarisnya yang jadi jujur.
D dan E tidak bisa dibedakan secara model, jadi E dipilih karena alasan data (baris di atas
Rp 100 jt/m² memang bukan properti nyata), bukan karena angkanya lebih bagus.

## 13. Dua cacat yang ketemu di jalan dan lebih besar dari yang kucari

### 13.1 `usia_bangunan` menyimpan TAHUN dan UMUR sekaligus

Fakta terukur dari DB + `cloud_ml/model/meta.json`:

- 4.789 baris terisi (7,4 %). **3.117 di antaranya angka tahun (2010–2026)**, 1.669 benar-benar umur
  (0–100), 3 sisanya 100–200.
- 59.861 baris kosong lalu diimputasi median — dan median yang tersimpan di `meta.json` adalah
  **2.010**. Jadi **92,9 % baris latih membawa angka 2010.**
- Mobile hanya pernah mengirim **0 atau 10** (`const kondisiUsia = {'Baru': 0, 'Bekas': 10}`,
  `home_screen.dart:15`). Dua angka itu ada di **93 baris** dari 64.650.
- Model ter-deploy tetap memakai kolom ini sebagai pemisah di **300/300 pohon** (239.867 simpul),
  dengan ambang 0,5 … 2.025,5 — sebagian besar belajar dari blok tahun, bukan dari umur.

Efek perbaikannya kuukur (normalisasi `>1900 → 2026 − nilai` **sebelum** imputasi): median kolom jadi
10 dan 99,9 % baris masuk akal — **tapi metrik agregat tidak bergerak** (MAE 1.834,6 jt → 1.836,9 jt;
median galat tetap 1,18×). Yang bergerak justru **angka yang diterima user**: untuk input persis
bentuk aplikasi, prediksi bergeser **+20,5 % rata-rata** (Surabaya 120/90 m² 3 kamar: Rp 1,068 M →
Rp 1,331 M). Dan ada jebakan: setelah diperbaiki, "Bekas" (10 thn) justru diprediksi **lebih mahal**
dari "Baru" (0 thn) di Surabaya (+4,5 %; +14 % kalau digabung bersih-bersih ekor) — arah yang salah
secara ekonomi, karena 1.669 baris umur asli itu sebagian besar rumah lama berukuran besar di
Surabaya kota. Jadi ini **keputusan produk**, bukan perbaikan sekutu: pilihan yang ada di meja tim —
(a) normalisasi satuan lalu perlakukan sebagai fitur kasar, (b) buang kolomnya (penting 0 %, toh
hampir konstan), atau (c) ganti jadi kategori `Baru/Bekas` dua nilai yang sama dengan UI. Aku belum
menyentuh ini sama sekali.

### 13.2 Kolom fitur juga mengandung placeholder — dan model sudah belajar darinya

Sekali lihat distributions, langsung kelihatan: `jumlah_kamar` maksimum **405.000.000**,
`jumlah_kamar_mandi` **934.000.000**, `luas_bangunan` **9.876.543.000** (Surabaya, rumahnya 750 juta),
`luas_m2` **70.000.000**. Yang serius: di model ter-deploy percabangan sudah dibuat **pada nilai itu** —
ambang `jumlah_kamar` sampai **202.500.002,5**, `jumlah_kamar_mandi` **467.000.005,0**, `luas_bangunan`
**36.500.000**. Ambang ini tidak akan pernah tersentuh input user, tapi memecah pohon dan membuang
kapasitas belajar. `luas_bangunan` adalah fitur terkuat (bobot **46,0 %**), jadi ini bukan catatan kaki.
Belum kuperbaiki — aturannya sama dengan §12.1 (batas per kolom), tinggal putuskan angkanya.


## Lampiran — angka mentah yang dikutip

- `ml/metrics.json` hasil training terkini: regresi RF **R² 0,4915**, MAE log10 0,1586, MAE rupiah
  Rp 1,83 miliar · klasifikasi **akurasi 0,8647** · baseline Linear Regression R² 0,0002.
- `database/properti.db`: 64.650 baris layak latih, 595 lokasi, 36 lokasi dengan n≥400.
- `meta.json:city_tiers`: 595 nama lokasi, 64.650 baris. Kalau dipecah per `n` (aturan baru):
  **118** nama bern≥100 · 141 di 25–99 · 336 di bawah 25. Kolom `tier` di file itu masih memakai
  label lama 5 tingkat (88/30/58/176/243) — belum ada training ulang, dan tidak ada yang
  membacanya lagi (§9).
- `cloud_ml/model/cakupan_wilayah.json` (baru): **403** entitas `wilayah.json` terpetakan →
  **118** bern≥100 · 73 di 25–99 · 212 di bawah 25. Sisa 112 entitas tidak punya baris sama sekali.
- `dataset/cakupan_514.csv`: 515 entitas → tier 1: 92, 2: 26, 3: 39, 4: 105, 5: 137, tanpa data: 116.
- `mobile/assets/data/wilayah.json`: 515 entitas; `didukung=true` **203 sebelum**, **118 sesudah**
  `ml/build_wilayah.py` (§7).
- Sebaran antar-benih (MAE log10 min–maks): N=5 0,286–0,290 · N=25 0,232–0,262 · N=50 0,205–0,214 · N=100 0,180–0,186 · N=150 0,170–0,180 · N=200 0,156–0,164.
- **Resep mengukur ulang §11** (tanpa training, tanpa menulis berkas — ini yang kupakai 22 Okt):

  ```python
  import sys, numpy as np, joblib
  sys.path.insert(0, 'ml')                      # pakai fungsi train.py supaya preprocessing-nya sama
  from sklearn.model_selection import train_test_split
  from train import load_and_clean, NUM_FEATURES, CAT_FEATURES, TARGET_REG, TARGET_CLF

  df, _ = load_and_clean()                      # sumber database/properti.db
  X, y, c = df[NUM_FEATURES + CAT_FEATURES], df[TARGET_REG], df[TARGET_CLF]
  _, Xte, _, yte, _, _ = train_test_split(X, y, c, test_size=0.2, random_state=42)
  reg = joblib.load('cloud_ml/model/price_regression.joblib')   # berkas model kita sendiri
  p = 10 ** np.asarray(reg.predict(Xte))          # estimasi dalam rupiah
  t = 10 ** np.asarray(yte)                       # harga asli dalam rupiah
  faktor = np.maximum(p / t, t / p)               # >=1; ini "berapa kali meleset"
  print(np.percentile(faktor, [50, 75, 90, 99]))  # 1,18  1,48  2,06  25,0
  print(((t >= p * 0.75) & (t <= p * 1.25)).mean())   # 0,62 -> cakupan rentang yang ditampilkan
  ```
  (Fungsi `evaluate_regression` / `evaluate_classifier` di `ml/train.py` juga bisa dipakai langsung
  untuk mendapat angka yang seformat dengan `ml/metrics.json`.)
- Test mobile `wilayah_service_test.dart:141` dulunya mengunci 203; kini 118 dengan komentar yang
  menunjuk `ml/build_wilayah.py`. Kalau training berikutnya mengubah sebaran data, jalankan ulang
  generator lalu sesuaikan angka itu — urutan yang benar memang begitu.
- Skrip & hasil kurva belajar: `tmp/kurva_belajar.py`, `tmp/kurva_belajar.json`, log `tmp/kurva2.log`
  (run pertama `tmp/kurva.log` dibuang karena jumlah barisnya salah — lihat §2/§3).
- Generator + laporan `--cek` terakhir (22 Okt): 595 lokasi / 64.650 baris → 403 entitas dikenali,
  **118 aman**, 0 bendera berubah. 34 nama tak terpetakan (998 baris) = **27 Lorong 2 (940) + 7 sisa
  (58)**; dan **158 entitas berejaan ganda**. Tujuh nama sisa itu, lengkap: Daerah Istimewa Yogyakarta 45 ·
  Pasir 5 · Madura 3 · Kabupaten Pahuwato 2 · Pangkajene 1 · Papua Selatan 1 · Kabupaten Mamuju Utara 1.
  Ejaan ganda: **245** entitas satu ejaan, **158** dua ejaan (tidak ada yang tiga), **21.169 baris
  (±33 %)** duduk di entitas berejaan ganda; aman **118** kalau digabung vs **103** kalau hanya memakai
  kategori tunggal → **15** wilayah aman hanya karena pengjumlahan.

- **Ekor harga (§12)**: persentil `harga/luas_m2` DB = p50 Rp 6,93 jt · p90 Rp 21,1 jt · p99 Rp 52 jt ·
  p99,9 Rp 1,46 miliar · maks Rp 12,48 miliar per m². Yang terpotong oleh aturan
  (`>1e8/m2` ATAU `luas_m2<10`): **167 baris**; versi kandidat lain: `harga>1e12` 15 · `>1e9/m2` 77 ·
  `>1e9/m2`+tanah<10 99 · `>5e7/m2`+tanah<10 741. **Semua kandidat menjaga jumlah wilayah aman di 118**
  (tidak ada yang jatuh dari garis 100). Harga maks DB sesudah filter: Rp 450 miliar.
- **Perbandingan jujur lengan A/B/D/E di set uji tetap** ada di tabel §12.3; skripnya
  `tmp/ukur_ekor.py` (buang hanya dari sisi latih, nilai semua lengan pada 12.930 baris uji yang sama).
  Peringatan method: `tmp/ukur_peningkatan.py` (lengan A–E, 22 Okt lebih awal) MEMBELIH set uji per
  lengan sehingga "MAE turun 57 %" di lengan B adalah artefak penggaris, dan kolom R²-nya salah
  (`r2_score(rupiah, prediksi_log10)` → −0,001). Pakai `tmp/ukur_ekor.py` sebagai acuan.
- **Usia & placeholder fitur (§13)**: `usia_bangunan` terisi 4.789 (3.117 >200, 1.669 ≤100, 3 di
  100–200), `meta.json:median_usia_bangunan` = **2.010**, baris latih yang membawa 2010 = **60.052
  (92,9 %)**, baris bernilai 0 atau 10 = **93**. Model ter-deploy: kolom usia jadi pemisah di
  300/300 pohon, 239.867 simpul, ambang 0,5 … 2.025,5. Ambang maksimum per kolom fitur:
  `jumlah_kamar` 202.500.002,5 · `jumlah_kamar_mandi` 467.000.005,0 · `luas_bangunan` 36.500.000.
  Feature importance: `luas_bangunan` 46,0 % · `luas_m2` 23,4 % · `jumlah_kamar_mandi` 4,7 % ·
  `lokasi_Batam` 3,6 % · `jumlah_kamar` 2,6 %. Skripnya `tmp/ukur_usia.py` (per lengan set ujinya
  ikut berubah, jadi A↔C dan B↔D saja yang bisa dibandingkan; perbandingan ekor yang adil ada di
  `tmp/ukur_ekor.py`).

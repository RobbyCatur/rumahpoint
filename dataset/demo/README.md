# Demo impor CSV panel admin

Berkas di folder ini dipakai untuk mendemokan fitur **Impor CSV** di
`/admin/properti` (tombol **Impor CSV**). Keduanya dibuat dari listing asli
Surabaya di `dataset/raw_sources/99co_surabaya.csv` dan
`dataset/raw_sources/rumah123_surabaya.csv`, bukan data karangan.

## Berkas

| Berkas | Isi | Hasil yang diharapkan saat diimpor |
|---|---|---|
| `impor_demo_valid.csv` | 28 listing asli Surabaya yang belum ada di `database/properti.db` | Semua 28 baris masuk dengan sumber `impor-csv`. Kategori harga kosong dihitung otomatis dari median kota Surabaya. |
| `impor_demo_kesalahan.csv` | 5 baris yang sengaja dibuat salah | Impor **dibatalkan seluruhnya**; tidak ada baris yang masuk. Laporan menampilkan baris 2–6 beserta alasannya. |

`impor_demo_valid.csv` sengaja memuat kolom `usia_bangunan` (sebagian berisi
tahun dari listing asli, sebagian kosong) untuk menunjukkan bahwa kolom itu
**diterima lalu diabaikan** — impor tidak menyimpan nilai usia. Satu baris juga
dibiarkan tanpa `luas_bangunan` untuk menguji kolom opsional.

## Isi laporan galat `impor_demo_kesalahan.csv`

Baris data dihitung mulai baris 2 (baris 1 = header):

- Baris 2: lokasi `Atlantis` tidak terdaftar/tidak aktif.
- Baris 3: `luas_m2` harus berupa angka (`seratus`).
- Baris 4: `luas_m2` minimal 10 m2 (`8.5`).
- Baris 5: harga per m2 melebihi batas Rp 100.000.000.
- Baris 6: `kategori_harga` harus kosong, `Murah`, atau `Mahal` (`Menengah`).

## Kunci duplikat

Opsi **“Lewati duplikat persis”** aktif secara default. Duplikat persis berarti
kombinasi kota kanonik, `luas_m2`, `luas_bangunan`, `jumlah_kamar`,
`jumlah_kamar_mandi`, dan `harga` sudah ada di database. Jadi:

- impor pertama `impor_demo_valid.csv` → 28 baris ditambahkan;
- impor ulang berkas yang sama → 28 baris dilewati, tidak ada data baru;
- bila kotak centang dilepas, baris yang sama boleh masuk lagi sebagai duplikat.

## Membangun ulang data demo

Dari akar repo (membutuhkan `database/properti.db` yang sudah di-seed):

```bash
python dataset/buat_demo_impor.py
```

Skrip membaca listing mentah, menyaring baris yang tidak sah dengan aturan
impor, membuang kunci yang sudah ada di DB, lalu menulis ulang kedua CSV.
Karena DB bisa bertambah, daftar baris unseen dapat berubah setelah reseed atau
impor sebelumnya — jalankan ulang skrip bila perlu.

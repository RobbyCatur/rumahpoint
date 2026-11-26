-- 001_properti: tabel data latih. Berkas ini dulu tidak ada - DDL hidup di
-- database/seed.py, sehingga `migrate.py` pada DB kosong gagal (002 ALTER tabel
-- yang belum ada) dan skema punya dua sumber. Sekarang seed.py tinggal mengisi baris.
-- Kolom city_id sengaja TIDAK di sini: menambahkannya lewat 002_cities.sql agar
-- DB lama dan DB baru menempuh jalur migrasi yang sama.
CREATE TABLE IF NOT EXISTS properti (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    sumber TEXT,
    lokasi TEXT NOT NULL,
    luas_m2 REAL NOT NULL,
    luas_bangunan REAL,
    jumlah_kamar INTEGER,
    jumlah_kamar_mandi INTEGER,
    usia_bangunan INTEGER,
    harga REAL NOT NULL,
    kategori_harga TEXT
);

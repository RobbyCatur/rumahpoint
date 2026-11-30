-- 010_history: riwayat prediksi per user (server-authoritative + cache offline di
-- mobile). Kolom input memakai nama yang sama dengan POST /predict cloud_ml supaya
-- satu payload bisa dipakai dua-duanya. created_at diisi server, bukan client, agar
-- urutan riwayat tidak bisa digeser perangkat.
-- Yang TIDAK disimpan dan dihitung saat dibaca: provinsi (join cities), kondisi
-- (turunan usia_bangunan), didukung (turunan cakupan_wilayah), string Rupiah
-- (format ada di lapisan tampilan).
-- ON DELETE CASCADE: akun dihapus -> riwayatnya ikut (hak hapus data user).
CREATE TABLE IF NOT EXISTS history (
    id INTEGER PRIMARY KEY,
    user_id INTEGER NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    city_id INTEGER REFERENCES cities(id),
    lokasi TEXT NOT NULL,
    luas_m2 REAL NOT NULL CHECK (luas_m2 > 0),
    luas_bangunan REAL,
    jumlah_kamar INTEGER,
    jumlah_kamar_mandi INTEGER,
    usia_bangunan INTEGER,
    estimasi_harga REAL NOT NULL CHECK (estimasi_harga > 0),
    rentang_bawah REAL,
    rentang_atas REAL,
    kategori_harga TEXT CHECK (kategori_harga IN ('Murah', 'Mahal')),
    confidence REAL CHECK (confidence >= 0 AND confidence <= 1),
    created_at TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE INDEX IF NOT EXISTS idx_history_user_created ON history(user_id, created_at DESC, id DESC);
CREATE INDEX IF NOT EXISTS idx_history_city ON history(city_id);

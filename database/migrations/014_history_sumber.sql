-- 014_history_sumber: bedakan riwayat hasil "Cek harga rumah" (prediksi) dengan
-- hasil "Cari dari budget" (rekomendasi). Sebelumnya kedua fitur tidak bisa
-- dibedakan, sehingga filter dan panel admin hanya melihat satu jenis.
-- `budget` menyimpan nominal anggaran yang dipakai; NULL untuk entri prediksi.
-- Riwayat lama diisi 'prediksi' lewat DEFAULT, jadi tidak perlu backfill manual.
ALTER TABLE history ADD COLUMN sumber TEXT NOT NULL DEFAULT 'prediksi'
    CHECK (sumber IN ('prediksi', 'budget'));
ALTER TABLE history ADD COLUMN budget REAL CHECK (budget IS NULL OR budget > 0);
CREATE INDEX IF NOT EXISTS idx_history_user_sumber ON history(user_id, sumber);

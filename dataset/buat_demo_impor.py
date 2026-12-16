"""Bangun berkas demo impor CSV panel admin dari listing asli Surabaya.

Sumber baris valid: `dataset/raw_sources/99co_surabaya.csv` dan
`dataset/raw_sources/rumah123_surabaya.csv`. Baris disaring dengan aturan yang
sama seperti impor panel admin, lalu dibuang bila kunci duplikat persisnya sudah
ada di `database/properti.db`. Hasilnya ditulis ke `dataset/demo/`:

- `impor_demo_valid.csv`     : 28 listing asli Surabaya yang belum ada di DB.
- `impor_demo_kesalahan.csv` : 5 baris sengaja salah (rollback + laporan galat).

Jalankan dari akar repo: `python dataset/buat_demo_impor.py`
"""
from __future__ import annotations

import csv
from pathlib import Path

AKAR = Path(__file__).resolve().parent.parent
DB = AKAR / "database" / "properti.db"
RAW = [
    AKAR / "dataset" / "raw_sources" / "99co_surabaya.csv",
    AKAR / "dataset" / "raw_sources" / "rumah123_surabaya.csv",
]
TUJUAN = AKAR / "dataset" / "demo"

JML_99CO = 20
JML_RUMAH123 = 8

KOLOM_VALID = [
    "lokasi",
    "luas_m2",
    "luas_bangunan",
    "jumlah_kamar",
    "jumlah_kamar_mandi",
    "usia_bangunan",
    "harga",
]

# Lima kesalahan berbeda, satu baris satu alasan, agar laporan impor mudah dibaca.
BARIS_SALAH = [
    ["Atlantis", "100", "80", "3", "2", "1200000000", ""],
    ["Surabaya", "seratus", "80", "3", "2", "1200000000", ""],
    ["Surabaya", "8.5", "80", "3", "2", "500000000", ""],
    ["Surabaya", "100", "80", "3", "2", "99000000000", ""],
    ["Surabaya", "100", "80", "3", "2", "1200000000", "Menengah"],
]
KOLOM_SALAH = [
    "lokasi",
    "luas_m2",
    "luas_bangunan",
    "jumlah_kamar",
    "jumlah_kamar_mandi",
    "harga",
    "kategori_harga",
]


def _kunci(lt, lb, kt, km, harga):
    return (
        round(float(lt), 4),
        None if lb is None else round(float(lb), 4),
        int(kt),
        int(km),
        round(float(harga), 2),
    )


def _kunci_db_surabaya(con):
    baris = con.execute(
        "SELECT id FROM cities WHERE LOWER(TRIM(nama)) = 'surabaya'"
        " AND status = 'aktif'"
    ).fetchone()
    if baris is None:
        raise SystemExit("Kota kanonik Surabaya tidak ditemukan di tabel cities.")
    cid = baris["id"]
    kunci = set()
    for r in con.execute(
        "SELECT luas_m2, luas_bangunan, jumlah_kamar, jumlah_kamar_mandi, harga"
        " FROM properti WHERE city_id = ?",
        (cid,),
    ):
        if r["luas_m2"] is None or r["harga"] is None:
            continue
        if r["jumlah_kamar"] is None or r["jumlah_kamar_mandi"] is None:
            continue
        kunci.add(
            _kunci(
                r["luas_m2"],
                r["luas_bangunan"],
                r["jumlah_kamar"],
                r["jumlah_kamar_mandi"],
                r["harga"],
            )
        )
    return kunci


def _kandidat(path: Path, sudah_ada: set):
    hasil = []
    kunci_berkas = set()
    with path.open(encoding="utf-8-sig", newline="") as f:
        for baris in csv.DictReader(f):
            try:
                lt = float(baris["luas_m2"])
                harga = float(baris["harga"])
                lb_raw = (baris.get("luas_bangunan") or "").strip()
                lb = float(lb_raw) if lb_raw else None
                kt = int(float(baris["jumlah_kamar"]))
                km = int(float(baris["jumlah_kamar_mandi"]))
            except (KeyError, TypeError, ValueError):
                continue
            if lt < 10 or harga <= 0 or harga / lt > 1e8:
                continue
            if lb is not None:
                if lb <= 0:
                    lb = None
                elif lb > 100_000:
                    continue
            if not (0 <= kt <= 50 and 0 <= km <= 50):
                continue
            kunci = _kunci(lt, lb, kt, km, harga)
            if kunci in sudah_ada or kunci in kunci_berkas:
                continue
            kunci_berkas.add(kunci)
            hasil.append(
                {
                    "lokasi": "Surabaya",
                    "luas_m2": baris["luas_m2"].strip(),
                    "luas_bangunan": lb_raw,
                    "jumlah_kamar": str(kt),
                    "jumlah_kamar_mandi": str(km),
                    "usia_bangunan": (baris.get("usia_bangunan") or "").strip(),
                    "harga": baris["harga"].strip(),
                }
            )
    return hasil


def _pilih_merata(daftar, jumlah):
    if len(daftar) <= jumlah:
        return list(daftar)
    if jumlah <= 1:
        return daftar[:jumlah]
    indeks = [round(i * (len(daftar) - 1) / (jumlah - 1)) for i in range(jumlah)]
    hasil = []
    for i in indeks:
        if daftar[i] not in hasil:
            hasil.append(daftar[i])
    for item in daftar:
        if len(hasil) >= jumlah:
            break
        if item not in hasil:
            hasil.append(item)
    return hasil[:jumlah]


def main():
    import sqlite3

    if not DB.exists():
        raise SystemExit(f"DB tidak ditemukan: {DB}")
    con = sqlite3.connect(DB)
    con.row_factory = sqlite3.Row
    try:
        sudah_ada = _kunci_db_surabaya(con)
    finally:
        con.close()

    kandidat_99co = _kandidat(RAW[0], sudah_ada)
    kandidat_rumah123 = _kandidat(RAW[1], sudah_ada)

    pilihan = _pilih_merata(kandidat_99co, JML_99CO)
    # Sertakan satu baris tanpa luas_bangunan agar kolom opsional ikut teruji.
    tanpa_lb = next(
        (r for r in kandidat_99co if not r["luas_bangunan"]),
        None,
    )
    if tanpa_lb is not None and tanpa_lb not in pilihan:
        pilihan[-1] = tanpa_lb

    pilihan.extend(_pilih_merata(kandidat_rumah123, JML_RUMAH123))

    # Pastikan tidak ada duplikat di dalam berkas.
    unik = []
    terlihat = set()
    for r in pilihan:
        k = (
            r["luas_m2"],
            r["luas_bangunan"],
            r["jumlah_kamar"],
            r["jumlah_kamar_mandi"],
            r["harga"],
        )
        if k not in terlihat:
            terlihat.add(k)
            unik.append(r)

    TUJUAN.mkdir(parents=True, exist_ok=True)
    valid_path = TUJUAN / "impor_demo_valid.csv"
    with valid_path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.DictWriter(f, fieldnames=KOLOM_VALID, lineterminator="\n")
        writer.writeheader()
        writer.writerows(unik)

    salah_path = TUJUAN / "impor_demo_kesalahan.csv"
    with salah_path.open("w", encoding="utf-8", newline="") as f:
        writer = csv.writer(f, lineterminator="\n")
        writer.writerow(KOLOM_SALAH)
        writer.writerows(BARIS_SALAH)

    print(f"Tulis {valid_path}: {len(unik)} baris valid")
    print(f"Tulis {salah_path}: {len(BARIS_SALAH)} baris salah")


if __name__ == "__main__":
    main()

"""Cadangkan properti.db memakai SQLite backup API (aman saat WAL/Serie aktif).

Jalankan: python database/backup.py [--keep 7]
Hasil: backups/properti-YYYYmmdd-HHMMSS.db; yang lebih tua dari `--keep` dihapus.
Env RP_DB untuk sumber lain. Tambahkan ke cron harian di VPS.
"""
import argparse
import glob
import os
import sqlite3
from datetime import datetime

BASE = os.path.dirname(os.path.abspath(__file__))
DEFAULT_DB = os.path.join(BASE, "properti.db")
FOLDER = os.path.join(os.path.dirname(BASE), "backups")


def jalankan(sumber, keep=7):
    os.makedirs(FOLDER, exist_ok=True)
    nama = f"properti-{datetime.now().strftime('%Y%m%d-%H%M%S')}.db"
    tujuan = os.path.join(FOLDER, nama)
    asal = sqlite3.connect(sumber)
    target = sqlite3.connect(tujuan)
    try:
        asal.backup(target)  # konsisten walau ada penulisan bersamaan
    finally:
        target.close()
        asal.close()
    lama = sorted(glob.glob(os.path.join(FOLDER, "properti-*.db")))[:-keep]
    for f in lama:
        os.remove(f)
    print(f"[backup] {tujuan} ({len(lama)} cadangan lama dihapus)")
    return tujuan


def main():
    ap = argparse.ArgumentParser(description="Cadangkan database Rumah Point")
    ap.add_argument("--keep", type=int, default=7)
    args = ap.parse_args()
    jalankan(os.getenv("RP_DB", DEFAULT_DB), max(args.keep, 1))


if __name__ == "__main__":
    main()

"""Bangun `cloud_ml/model/profil_kota.json` dari dataset properti.

Profil dipakai `POST /recommend-budget`: mengisi detail opsional yang tidak
diisi user dengan nilai tipikal kota, dan menyusun tiga kandidat di sekitar
budget. Semua angka dihitung dari baris yang sama dengan data latih, bukan
diketik manual.

    python ml/build_profil_kota.py
    python ml/build_profil_kota.py --cek
"""

import argparse
import json
import re
import sqlite3
import statistics
import unicodedata
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
DB_PATH = ROOT / "database" / "properti.db"
ASSET_PATH = ROOT / "mobile" / "assets" / "data" / "wilayah.json"
OUT_PATH = ROOT / "cloud_ml" / "model" / "profil_kota.json"


def _norm(value):
    s = unicodedata.normalize("NFKC", str(value)).lower().replace("&", " ")
    s = re.sub(r"\bdan\b", " ", s)
    return re.sub(r"[^a-z0-9]+", "", s)


def _urai(nama):
    s = re.sub(r"\s+", " ", str(nama).strip())
    m = re.match(r"^(?:kab\.?|kabupaten)\s+(.*)$", s, flags=re.IGNORECASE)
    if m:
        return "kab", _norm(m.group(1))
    m = re.match(r"^kota\s+(.*)$", s, flags=re.IGNORECASE)
    if m:
        return "kota", _norm(m.group(1))
    return "telanjang", _norm(s)


def _indeks_asset(wilayah):
    kab, kota = {}, {}
    for prov in wilayah:
        for ent in prov["kabupatenKota"]:
            tipe, inti = _urai(ent["nama"])
            if tipe == "kab":
                kab.setdefault(inti, (prov["nama"], ent["nama"]))
            else:
                kota.setdefault(inti, (prov["nama"], ent["nama"]))
    return kab, kota


def _entitas_asset(nama, kab, kota):
    tipe, inti = _urai(nama)
    if tipe == "kab":
        target = kab.get(inti) or kota.get(inti)
    elif tipe == "kota":
        target = kota.get(inti) or kab.get(inti)
    else:
        target = kota.get(inti) or kab.get(inti)
    if target is None:
        inti_utuh = _norm(nama)
        target = kota.get(inti_utuh) or kab.get(inti_utuh)
    return target


def _median(values):
    return round(float(statistics.median(values)), 2) if values else None


def _quantile(values, q):
    if not values:
        return None
    urut = sorted(values)
    posisi = (len(urut) - 1) * q
    bawah = int(posisi)
    atas = min(bawah + 1, len(urut) - 1)
    pecahan = posisi - bawah
    return round(float(urut[bawah] * (1 - pecahan) + urut[atas] * pecahan), 2)


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--cek", action="store_true")
    args = ap.parse_args()

    asset = json.loads(ASSET_PATH.read_text(encoding="utf-8"))
    kab, kota = _indeks_asset(asset)
    provinsi_asset = {
        ent["nama"]: prov["nama"]
        for prov in asset
        for ent in prov["kabupatenKota"]
    }

    conn = sqlite3.connect(DB_PATH)
    rows = conn.execute(
        """
        SELECT c.nama, p.luas_m2, p.luas_bangunan, p.jumlah_kamar,
               p.jumlah_kamar_mandi, p.usia_bangunan, p.harga
        FROM properti p
        JOIN cities c ON c.id = p.city_id
        """
    ).fetchall()
    conn.close()

    per_entity = defaultdict(list)
    model_counts = defaultdict(lambda: defaultdict(int))
    tak_dikenal = defaultdict(int)

    for (nama_kota, luas, lb, kamar, km, usia, harga) in rows:
        target = _entitas_asset(nama_kota, kab, kota)
        if target is None:
            tak_dikenal[nama_kota] += 1
            continue
        _, entitas = target
        per_entity[entitas].append((luas, lb, kamar, km, usia, harga))
        model_counts[entitas][nama_kota] += 1

    profil = {}
    for entitas, data in per_entity.items():
        luas = [r[0] for r in data if r[0] and r[0] > 0]
        lb = [r[1] for r in data if r[1] and r[1] > 0]
        kamar = [r[2] for r in data if r[2] and r[2] > 0]
        km = [r[3] for r in data if r[3] and r[3] > 0]
        usia = [r[4] for r in data if r[4] is not None and r[4] >= 0]
        harga = [r[5] for r in data if r[5] and r[5] > 0]
        per_m2 = [
            r[5] / r[0]
            for r in data
            if r[5] and r[0] and r[5] > 0 and r[0] > 0
        ]
        if not (luas and harga and per_m2):
            continue

        model_lokasi = max(model_counts[entitas].items(), key=lambda kv: kv[1])[0]
        profil[entitas] = {
            "provinsi": provinsi_asset.get(entitas, ""),
            "model_lokasi": model_lokasi,
            "n": len(data),
            "median_luas_m2": _median(luas),
            "p25_luas_m2": _quantile(luas, 0.25),
            "p75_luas_m2": _quantile(luas, 0.75),
            "median_luas_bangunan": _median(lb),
            "median_kamar": int(_median(kamar) or 0),
            "median_kamar_mandi": int(_median(km) or 0),
            "median_usia": int(_median(usia) or 0),
            "median_harga": _median(harga),
            "p25_harga": _quantile(harga, 0.25),
            "p75_harga": _quantile(harga, 0.75),
            "median_harga_per_m2": _median(per_m2),
        }

    print(f"{len(rows)} baris DB -> {len(profil)} entitas wilayah berprofil.")
    if tak_dikenal:
        total = sum(tak_dikenal.values())
        print(f"{len(tak_dikenal)} nama kota tidak ada di asset ({total} baris) dilewati.")
        for nama, n in sorted(tak_dikenal.items(), key=lambda kv: -kv[1])[:10]:
            print(f"  {nama:<34} {n:>5}")
    if args.cek:
        print("--cek: file tidak ditulis.")
        return

    OUT_PATH.write_text(
        json.dumps(profil, ensure_ascii=False, separators=(",", ":"), sort_keys=True),
        encoding="utf-8",
    )
    print(f"Tulis {OUT_PATH.relative_to(ROOT)} ({OUT_PATH.stat().st_size / 1024:.0f} KB).")


if __name__ == "__main__":
    main()

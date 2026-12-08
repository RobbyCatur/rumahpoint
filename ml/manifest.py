"""Tulis `cloud_ml/model/training_manifest.json` — akta asal-usul artefak latih.

Skrip ini TIDAK melatih dan TIDAK mengubah model, `meta.json`, `cakupan_wilayah.json`,
maupun `ml/metrics.json`. Ia hanya membaca artefak yang sudah ada lalu mencatat:
commit git, hash setiap berkas, versi pustaka, jumlah baris latih/uji, dan isi metrik.
Gunanya menjawab pertanyaan "model yang jalan ini dilatih dari data dan kode versi mana?"
dalam satu berkas, tanpa menyalin angka secara manual (temuan P0 #1 di
docs/AUDIT-ML-VPS-2026-11-17.md).

Pemakaian:
  python ml/manifest.py            # tulis manifest
  python ml/manifest.py --cek      # bandingkan hash tersimpan vs berkas sekarang
"""
import argparse
import hashlib
import json
import os
import platform
import sqlite3
import subprocess
import sys
from datetime import datetime, timezone

BASE = os.path.dirname(os.path.abspath(__file__))
AKAR = os.path.dirname(BASE)
MODEL_DIR = os.path.join(AKAR, "cloud_ml", "model")
MANIFEST = os.path.join(MODEL_DIR, "training_manifest.json")

if BASE not in sys.path:
    sys.path.insert(0, BASE)

# Berkas yang menentukan isi model. Path relatif terhadap akar repo supaya
# manifest terbaca sama di laptop maupun di VPS.
BERKAS_DIPANTAU = [
    "database/properti.db",
    "cloud_ml/model/meta.json",
    "cloud_ml/model/cakupan_wilayah.json",
    "cloud_ml/model/price_regression.joblib",
    "cloud_ml/model/kategori_classifier.joblib",
    "ml/metrics.json",
]

TEST_SIZE = 0.2
RANDOM_STATE = 42


def _sha256(path):
    """SHA-256 sebuah berkas, atau None bila berkas tidak ada (joblib tidak di-commit)."""
    if not os.path.exists(path):
        return None
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for potong in iter(lambda: f.read(1024 * 1024), b""):
            h.update(potong)
    return h.hexdigest()


def _hash_semua():
    return {rel: _sha256(os.path.join(AKAR, rel)) for rel in BERKAS_DIPANTAU}


def _git():
    """Commit dan status kotor repo; None bila git tidak tersedia."""
    try:
        commit = subprocess.run(
            ["git", "rev-parse", "HEAD"], cwd=AKAR, capture_output=True,
            text=True, check=True).stdout.strip()
        status = subprocess.run(
            ["git", "status", "--porcelain"], cwd=AKAR, capture_output=True,
            text=True, check=True).stdout.strip()
        return {"commit": commit, "kotor": bool(status)}
    except (OSError, subprocess.CalledProcessError):
        return {"commit": None, "kotor": None}


def _versi():
    """Versi pustaka yang memengaruhi artefak. Tidak mengimpor sklearn bila tak perlu."""
    versi = {"python": platform.python_version(), "platform": platform.platform()}
    for nama, modul in (("numpy", "numpy"), ("pandas", "pandas"),
                        ("scikit_learn", "sklearn"), ("joblib", "joblib")):
        try:
            versi[nama] = __import__(modul).__version__
        except Exception:
            versi[nama] = None
    return versi


def _ringkas_data():
    """Jumlah baris DB, baris bersih, dan pembagian latih/uji yang dipakai train.py."""
    import numpy as np
    from sklearn.model_selection import train_test_split

    import train  # impor lokal: skrip ini tetap jalan walau train.py sedang diubah

    db = os.path.join(AKAR, "database", "properti.db")
    baris_db = None
    if os.path.exists(db):
        con = sqlite3.connect(db)
        try:
            baris_db = con.execute("SELECT COUNT(*) FROM properti").fetchone()[0]
        except sqlite3.OperationalError:
            baris_db = None
        con.close()

    df, medians = train.load_and_clean()
    n = len(df)
    train_idx, test_idx = train_test_split(
        np.arange(n), test_size=TEST_SIZE, random_state=RANDOM_STATE)
    return {
        "baris_db": baris_db,
        "baris_bersih": n,
        "kota_kanonik": int(df["lokasi"].nunique()),
        "n_latih": int(len(train_idx)),
        "n_uji": int(len(test_idx)),
        "test_size": TEST_SIZE,
        "random_state": RANDOM_STATE,
        "median": {k: float(v) for k, v in medians.items()},
    }


def buat_manifest():
    metrics_path = os.path.join(BASE, "metrics.json")
    metrik = {}
    if os.path.exists(metrics_path):
        with open(metrics_path, encoding="utf-8") as f:
            metrik = json.load(f)

    manifest = {
        "dibuat": datetime.now(timezone.utc).isoformat(timespec="seconds"),
        "git": _git(),
        "versi": _versi(),
        "data": _ringkas_data(),
        "hash": _hash_semua(),
        "metrik": metrik,
    }
    os.makedirs(MODEL_DIR, exist_ok=True)
    with open(MANIFEST, "w", encoding="utf-8") as f:
        json.dump(manifest, f, ensure_ascii=False, indent=2)
        f.write("\n")
    return manifest


def cek():
    """Bandingkan hash di manifest dengan berkas sekarang. Kode keluar 1 bila beda."""
    if not os.path.exists(MANIFEST):
        print(f"[manifest] belum ada: {os.path.relpath(MANIFEST, AKAR)}")
        print("           jalankan `python ml/manifest.py` setelah training.")
        return 1
    with open(MANIFEST, encoding="utf-8") as f:
        lama = json.load(f)

    sekarang = _hash_semua()
    beda, hilang = [], []
    for rel in BERKAS_DIPANTAU:
        a, b = lama.get("hash", {}).get(rel), sekarang[rel]
        if a is None and b is None:
            continue
        if b is None:
            hilang.append(rel)
        elif a != b:
            beda.append(rel)

    print(f"[manifest] dibuat {lama.get('dibuat')} · commit {lama.get('git', {}).get('commit')}")
    for rel in beda:
        print(f"  BEDA  {rel}")
    for rel in hilang:
        print(f"  HILANG {rel}")
    if not beda and not hilang:
        print("  semua berkas dipantau cocok.")
        return 0
    print("  artefak tidak lagi cocok dengan manifest — latih ulang lalu tulis manifest baru.")
    return 1


def main():
    ap = argparse.ArgumentParser(description=__doc__,
                                 formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--cek", action="store_true",
                    help="bandingkan hash manifest dengan berkas sekarang")
    a = ap.parse_args()
    if a.cek:
        return cek()

    m = buat_manifest()
    d = m["data"]
    print(f"Manifest ditulis -> {os.path.relpath(MANIFEST, AKAR)}")
    print(f"  commit        : {m['git']['commit']} (kotor: {m['git']['kotor']})")
    print(f"  baris DB/bersih: {d['baris_db']} / {d['baris_bersih']}")
    print(f"  latih / uji   : {d['n_latih']} / {d['n_uji']}")
    print(f"  kota kanonik  : {d['kota_kanonik']}")
    kosong = [rel for rel, h in m["hash"].items() if h is None]
    if kosong:
        print(f"  berkas belum ada (dicatat null): {', '.join(kosong)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())

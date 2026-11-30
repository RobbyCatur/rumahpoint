"""
Utilitas bersama untuk notebook perbandingan model Rumah Point.

Semua notebook memakai fungsi di sini supaya data, pembersihan, fitur,
praproses, split, lipatan CV, dan metrik benar-benar identik. Modul ini juga
mengunduh dataset dari GitHub bila notebook dijalankan di Google Colab.
"""
from __future__ import annotations

import gc
import hashlib
import json
import os
import platform
import re
import tempfile
import time
import urllib.request
from datetime import datetime, timezone
from pathlib import Path
from typing import Any, Callable

import joblib
import numpy as np
import pandas as pd
import sklearn
from sklearn.compose import ColumnTransformer
from sklearn.ensemble import (
    GradientBoostingClassifier,
    GradientBoostingRegressor,
    RandomForestClassifier,
    RandomForestRegressor,
)
from sklearn.impute import SimpleImputer
from sklearn.linear_model import LinearRegression, LogisticRegression
from sklearn.metrics import (
    accuracy_score,
    confusion_matrix,
    f1_score,
    mean_absolute_error,
    mean_squared_error,
    precision_score,
    r2_score,
    recall_score,
    roc_auc_score,
)
from sklearn.model_selection import KFold, train_test_split
from sklearn.neighbors import KNeighborsClassifier, KNeighborsRegressor
from sklearn.pipeline import Pipeline
from sklearn.preprocessing import OneHotEncoder, StandardScaler

SEED = 42
TEST_SIZE = 0.2
N_SPLITS = 5

# Data 2026-11-17 memakai snapshot scraping 2022-2026. Tahun acuan dibuat tetap
# supaya hasil bisa direproduksi; usia hanya diuji di sel bukti, bukan fitur utama.
REFERENCE_YEAR = 2026
MAX_AGE = REFERENCE_YEAR - 1900

MIN_HARGA = 1_000_000
MAKS_HARGA = 1_000_000_000_000_000
MIN_LUAS_TANAH = 10
MAKS_LUAS_TANAH = 1_000_000
MAKS_HARGA_PER_M2 = 1e8
MAX_JUMLAH_KAMAR = 50
MAX_JUMLAH_KAMAR_MANDI = 50
MAX_LUAS_BANGUNAN = 100_000

NUM_FEATURES = ["luas_m2", "luas_bangunan", "jumlah_kamar", "jumlah_kamar_mandi"]
CAT_FEATURES = ["lokasi"]
AGE_FEATURE = "usia_bangunan_norm"
MAIN_FEATURES = NUM_FEATURES + CAT_FEATURES
AGE_FEATURES = MAIN_FEATURES + [AGE_FEATURE]
TARGET_REG = "log_harga"
TARGET_CLF = "label_klasifikasi"

RAW_BASE = os.getenv("RP_RAW_BASE", "https://raw.githubusercontent.com/RobbyCatur/rumahpoint/main")
CSV_REL = Path("dataset") / "properti_multi_kota.csv"
ASSET_REL = Path("mobile") / "assets" / "data" / "wilayah.json"

MODULE_DIR = Path(__file__).resolve().parent


def _find_repo_root() -> Path | None:
    candidates = [MODULE_DIR.parent, MODULE_DIR, Path.cwd(), Path.cwd().parent]
    seen = set()
    for candidate in candidates:
        try:
            candidate = candidate.resolve()
        except OSError:
            continue
        if candidate in seen:
            continue
        seen.add(candidate)
        if (candidate / CSV_REL).exists() and (candidate / ASSET_REL).exists():
            return candidate
    return None


REPO_ROOT = _find_repo_root()
DATA_DIR = (REPO_ROOT if REPO_ROOT else Path.cwd() / "perbandingan_data")
CSV_PATH = (REPO_ROOT / CSV_REL) if REPO_ROOT else DATA_DIR / CSV_REL.name
ASSET_PATH = (REPO_ROOT / ASSET_REL) if REPO_ROOT else DATA_DIR / ASSET_REL.name
OUTPUT_DIR = (REPO_ROOT / "docs" / "perbandingan_output") if REPO_ROOT else Path.cwd() / "perbandingan_output"
SPLIT_PATH = OUTPUT_DIR / "split.json"
FOLDS_PATH = OUTPUT_DIR / "folds.json"
FINGERPRINT_PATH = OUTPUT_DIR / "fingerprint.json"


def _download(url: str, dest: Path) -> None:
    dest.parent.mkdir(parents=True, exist_ok=True)
    print(f"[unduh] {url} -> {dest}", flush=True)
    urllib.request.urlretrieve(url, dest)


def ensure_inputs() -> None:
    if not CSV_PATH.exists():
        _download(f"{RAW_BASE}/{CSV_REL.as_posix()}", CSV_PATH)
    if not ASSET_PATH.exists():
        _download(f"{RAW_BASE}/{ASSET_REL.as_posix()}", ASSET_PATH)


def describe_environment() -> dict[str, str]:
    try:
        import xgboost
        xgb_version = xgboost.__version__
    except Exception:
        xgb_version = "tidak terpasang"
    return {
        "python": platform.python_version(),
        "platform": platform.platform(),
        "sklearn": sklearn.__version__,
        "pandas": pd.__version__,
        "numpy": np.__version__,
        "joblib": joblib.__version__,
        "xgboost": xgb_version,
    }


def parse_number(value: Any) -> float:
    """Ambil angka dari string Indonesia, termasuk '68.0 m2' dan 'Rp 542 Juta'."""
    if value is None:
        return np.nan
    if isinstance(value, (int, float, np.integer, np.floating)):
        return float(value) if not pd.isna(value) else np.nan
    if isinstance(value, str) and value.strip().lower() in {"", "nan", "none", "null", "-"}:
        return np.nan
    text = str(value).strip()
    match = re.search(r"-?\d[\d.,]*(?:[eE][+-]?\d+)?", text)
    if not match:
        return np.nan
    token = match.group(0).rstrip(".,")
    if "," in token and "." in token:
        if token.rfind(",") > token.rfind("."):
            token = token.replace(".", "").replace(",", ".")
        else:
            token = token.replace(",", "")
    elif "," in token:
        parts = token.split(",")
        if len(parts) > 2 and all(len(p) == 3 for p in parts[1:]):
            token = token.replace(",", "")
        elif len(parts) == 2 and len(parts[1]) == 3 and parts[0] not in {"-0", "0"}:
            token = token.replace(",", "")
        else:
            token = token.replace(",", ".")
    elif "." in token:
        parts = token.split(".")
        if len(parts) > 2 and all(len(p) == 3 for p in parts[1:]):
            token = token.replace(".", "")
        elif len(parts) == 2 and len(parts[1]) == 3 and parts[0] not in {"-0", "0"}:
            token = token.replace(".", "")
    try:
        number = float(token)
    except ValueError:
        return np.nan
    lower = text.lower()
    if "miliar" in lower or re.search(r"\bm\b", lower):
        number *= 1_000_000_000
    elif "juta" in lower:
        number *= 1_000_000
    elif "ribu" in lower:
        number *= 1_000
    return number


def parse_number_selftest() -> pd.DataFrame:
    cases = [
        ("68.0 m2", 68.0),
        ("Rp 1", 1.0),
        ("405.000.000", 405_000_000.0),
        ("1.200", 1_200.0),
        ("1.234,56", 1_234.56),
        ("1,234.56", 1_234.56),
        ("Rp 542 Juta", 542_000_000.0),
        ("1,2 M", 1_200_000_000.0),
        ("1.1111111111111112e+18", 1.1111111111111112e18),
        ("", np.nan),
        (None, np.nan),
    ]
    rows = []
    for raw, expected in cases:
        got = parse_number(raw)
        rows.append({
            "input": repr(raw),
            "harapan": expected,
            "hasil": got,
            "lulus": bool(np.isnan(got) and np.isnan(expected)) if isinstance(expected, float) and np.isnan(expected)
            else bool(np.isclose(got, expected, rtol=1e-12, atol=0)),
        })
    return pd.DataFrame(rows)


def load_raw() -> pd.DataFrame:
    ensure_inputs()
    df = pd.read_csv(CSV_PATH)
    df.columns = [str(c).strip() for c in df.columns]
    return df


def load_asset_names() -> tuple[set[str], dict[str, str]]:
    ensure_inputs()
    with open(ASSET_PATH, encoding="utf-8") as f:
        wilayah = json.load(f)
    names: set[str] = set()
    provinsi: dict[str, str] = {}
    for p in wilayah:
        for ent in p["kabupatenKota"]:
            nama = ent["nama"]
            names.add(nama)
            provinsi[nama] = p["nama"]
    return names, provinsi


def canonicalize_location(raw: Any, asset: set[str]) -> str | None:
    if raw is None:
        return None
    try:
        if pd.isna(raw):
            return None
    except (TypeError, ValueError):
        pass
    name = " ".join(str(raw).strip().split())
    if not name:
        return None
    name = name.replace("Jak. Utara", "Jakarta Utara").replace("Jak. Selatan", "Jakarta Selatan")
    if name in asset:
        return name
    if name.startswith("Kota "):
        bare = name[5:].strip()
        if bare in asset:
            return bare
    if name.startswith("Kabupaten "):
        return name
    kandidat_kab = "Kabupaten " + name
    if kandidat_kab in asset:
        return kandidat_kab
    kandidat_kota = "Kota " + name
    if kandidat_kota in asset:
        return kandidat_kota
    return name


def _drop_rows(df: pd.DataFrame, mask: pd.Series, report: dict, key: str) -> pd.DataFrame:
    before = len(df)
    out = df[mask].copy()
    report[key] = int(before - len(out))
    return out


def clean_data(raw: pd.DataFrame) -> tuple[pd.DataFrame, dict[str, Any]]:
    report: dict[str, Any] = {"raw_rows": int(len(raw))}
    df = raw.copy()

    for col in ["luas_m2", "luas_bangunan", "jumlah_kamar", "jumlah_kamar_mandi",
                "usia_bangunan", "harga"]:
        if col not in df.columns:
            df[col] = np.nan
        df[col] = df[col].map(parse_number)

    lokasi = df["lokasi"].astype("string").str.strip() if "lokasi" in df.columns else pd.Series(pd.NA, index=df.index)
    lokasi = lokasi.replace({"": pd.NA, "nan": pd.NA, "None": pd.NA})
    df["lokasi"] = lokasi

    df = _drop_rows(df, df["lokasi"].notna(), report, "drop_lokasi_kosong")
    df = _drop_rows(df, df["harga"].notna() & (df["harga"] > 0), report, "drop_harga_tidak_valid")
    df = _drop_rows(df, df["luas_m2"].notna() & (df["luas_m2"] > 0), report, "drop_luas_tidak_valid")
    df = _drop_rows(df, df["harga"] >= MIN_HARGA, report, "drop_harga_placeholder")
    df = _drop_rows(df, df["harga"] <= MAKS_HARGA, report, "drop_harga_terlalu_besar")
    df = _drop_rows(df, df["luas_m2"] >= MIN_LUAS_TANAH, report, "drop_luas_tanah_kecil")
    df = _drop_rows(df, df["luas_m2"] <= MAKS_LUAS_TANAH, report, "drop_luas_tanah_besar")
    df = _drop_rows(
        df,
        (df["harga"] / df["luas_m2"]) <= MAKS_HARGA_PER_M2,
        report,
        "drop_harga_per_m2",
    )

    df["luas_bangunan"] = df["luas_bangunan"].where(
        (df["luas_bangunan"] > 0) & (df["luas_bangunan"] <= MAX_LUAS_BANGUNAN)
    )
    df["jumlah_kamar"] = df["jumlah_kamar"].where(
        (df["jumlah_kamar"] >= 0) & (df["jumlah_kamar"] <= MAX_JUMLAH_KAMAR)
    )
    df["jumlah_kamar_mandi"] = df["jumlah_kamar_mandi"].where(
        (df["jumlah_kamar_mandi"] >= 0) & (df["jumlah_kamar_mandi"] <= MAX_JUMLAH_KAMAR_MANDI)
    )

    usia_mentah = df["usia_bangunan"].copy()
    tahun_mask = usia_mentah.between(1900, REFERENCE_YEAR)
    usia_norm = usia_mentah.where(~tahun_mask, REFERENCE_YEAR - usia_mentah)
    usia_norm = usia_norm.where(usia_norm.between(0, MAX_AGE), np.nan)
    df["usia_bangunan_norm"] = usia_norm
    report["usia_tahun_ke_umur"] = int(tahun_mask.sum())
    report["usia_nilai_mustahil_nan"] = int((usia_mentah.notna() & usia_norm.isna()).sum())
    report["usia_kosong"] = int(usia_mentah.isna().sum())

    df["lokasi_mentah"] = df["lokasi"]
    asset, _provinsi = load_asset_names()
    df["lokasi"] = df["lokasi"].map(lambda x: canonicalize_location(x, asset))
    lokasi_valid = df["lokasi"].notna() & (
        df["lokasi"].astype("string").str.strip() != ""
    )
    df = _drop_rows(df, lokasi_valid, report, "drop_lokasi_kanonik_kosong")

    changed = df["lokasi_mentah"].ne(df["lokasi"])
    mapping = (
        df.loc[changed, ["lokasi_mentah", "lokasi"]]
        .value_counts()
        .reset_index(name="baris")
    )
    if not mapping.empty:
        mapping["baris"] = mapping["baris"].astype(int)
        report["contoh_pemetaan"] = mapping.head(25).to_dict("records")
    else:
        report["contoh_pemetaan"] = []
    report["lokasi_mentah_unik"] = int(df["lokasi_mentah"].nunique())
    report["lokasi_kanonik_unik"] = int(df["lokasi"].nunique())
    report["lokasi_baris_dipetakan"] = int(changed.sum())
    report["lokasi_tidak_ada_di_aset"] = sorted(set(df["lokasi"]) - asset)

    df["log_harga"] = np.log10(df["harga"])
    median_kota = df.groupby("lokasi")["harga"].transform("median")
    df["kategori_harga"] = np.where(df["harga"] >= median_kota, "Mahal", "Murah")
    df["label_klasifikasi"] = (df["kategori_harga"] == "Mahal").astype(int)

    jumlah_per_kota = df["lokasi"].value_counts()
    report["kota_dengan_satu_baris"] = int((jumlah_per_kota == 1).sum())
    report["kategori"] = {str(k): int(v) for k, v in df["kategori_harga"].value_counts().items()}
    report["sumber"] = {str(k): int(v) for k, v in df["sumber"].value_counts().items()}
    report["baris_identik"] = int(df.duplicated().sum())
    report["median_luas_bangunan"] = float(df["luas_bangunan"].median())
    report["median_usia_bangunan_norm"] = float(df["usia_bangunan_norm"].median())
    report["missing_setelah"] = {
        col: int(df[col].isna().sum())
        for col in ["luas_m2", "luas_bangunan", "jumlah_kamar", "jumlah_kamar_mandi",
                    "usia_bangunan", "usia_bangunan_norm", "harga"]
    }

    usia_sumber = (
        df.assign(sumber=df["sumber"].fillna("tidak diketahui"))
        .groupby("sumber", dropna=False)
        .agg(baris=("usia_bangunan", "size"), usia_ada=("usia_bangunan", lambda s: int(s.notna().sum())))
        .reset_index()
    )
    usia_sumber["usia_persen"] = (usia_sumber["usia_ada"] / usia_sumber["baris"] * 100).round(2)
    report["usia_per_sumber"] = usia_sumber.sort_values("baris", ascending=False).to_dict("records")

    df = df.reset_index(drop=True)
    report["clean_rows"] = int(len(df))
    report["drop_total"] = int(report["raw_rows"] - report["clean_rows"])
    return df, report


def get_dataset() -> tuple[pd.DataFrame, dict[str, Any]]:
    return clean_data(load_raw())


def frame_sha256(df: pd.DataFrame) -> str:
    text = df.to_csv(index=False, lineterminator="\n", float_format="%.10g")
    return hashlib.sha256(text.encode("utf-8")).hexdigest()


def _index_sha256(values: Any) -> str:
    arr = np.asarray(values, dtype="<i8")
    return hashlib.sha256(arr.tobytes()).hexdigest()


def ensure_split(df: pd.DataFrame) -> tuple[dict[str, Any], np.ndarray, np.ndarray]:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    n_rows = len(df)
    if SPLIT_PATH.exists():
        with open(SPLIT_PATH, encoding="utf-8") as f:
            split = json.load(f)
        if int(split["n_rows"]) != n_rows:
            raise ValueError(
                f"Split lama untuk {split['n_rows']} baris, data sekarang {n_rows} baris. "
                "Hapus docs/perbandingan_output/split.json dan jalankan ulang notebook persiapan."
            )
        if int(split["seed"]) != SEED or float(split["test_size"]) != TEST_SIZE:
            raise ValueError(
                "split.json memakai seed/test_size berbeda. Hapus split.json, folds.json, "
                "dan fingerprint.json lalu jalankan ulang notebook persiapan."
            )
        train_idx = np.asarray(split["train_idx"], dtype=int)
        test_idx = np.asarray(split["test_idx"], dtype=int)
        train_hash = frame_sha256(df.iloc[train_idx])
        test_hash = frame_sha256(df.iloc[test_idx])
        if train_hash != split["train_sha256"] or test_hash != split["test_sha256"]:
            raise ValueError(
                "Isi data berubah dibanding split tersimpan (hash baris latih/uji tidak cocok). "
                "Hapus split.json, folds.json, dan fingerprint.json lalu jalankan notebook persiapan."
            )
        return split, train_idx, test_idx

    train_idx, test_idx = train_test_split(
        np.arange(n_rows), test_size=TEST_SIZE, random_state=SEED, shuffle=True
    )
    split = {
        "seed": SEED,
        "test_size": TEST_SIZE,
        "n_rows": int(n_rows),
        "n_train": int(len(train_idx)),
        "n_test": int(len(test_idx)),
        "train_idx": train_idx.astype(int).tolist(),
        "test_idx": test_idx.astype(int).tolist(),
        "train_sha256": frame_sha256(df.iloc[train_idx]),
        "test_sha256": frame_sha256(df.iloc[test_idx]),
        "train_index_sha256": _index_sha256(np.sort(train_idx)),
        "test_index_sha256": _index_sha256(np.sort(test_idx)),
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    with open(SPLIT_PATH, "w", encoding="utf-8") as f:
        json.dump(split, f, ensure_ascii=False, indent=2)
    return split, train_idx, test_idx


def ensure_folds(n_train: int) -> list[dict[str, Any]]:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    if FOLDS_PATH.exists():
        with open(FOLDS_PATH, encoding="utf-8") as f:
            folds = json.load(f)
        if (
            int(folds["n_train"]) != n_train
            or int(folds["n_splits"]) != N_SPLITS
            or int(folds["seed"]) != SEED
            or bool(folds["shuffle"]) is not True
        ):
            raise ValueError(
                "folds.json tidak cocok dengan jumlah baris latih atau pengaturan lipatan. "
                "Hapus folds.json lalu jalankan ulang."
            )
        return folds["folds"]

    kf = KFold(n_splits=N_SPLITS, shuffle=True, random_state=SEED)
    folds = []
    for i, (train_pos, test_pos) in enumerate(kf.split(np.arange(n_train))):
        folds.append({
            "fold": i,
            "train_pos": train_pos.astype(int).tolist(),
            "test_pos": test_pos.astype(int).tolist(),
            "train_index_sha256": _index_sha256(np.sort(train_pos)),
            "test_index_sha256": _index_sha256(np.sort(test_pos)),
            "n_train": int(len(train_pos)),
            "n_test": int(len(test_pos)),
        })
    payload = {
        "n_train": int(n_train),
        "n_splits": N_SPLITS,
        "shuffle": True,
        "seed": SEED,
        "folds": folds,
        "created_at": datetime.now(timezone.utc).isoformat(),
    }
    with open(FOLDS_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)
    return folds


def fingerprint_payload(
    df: pd.DataFrame,
    report: dict[str, Any],
    split: dict[str, Any],
    folds: list[dict[str, Any]],
) -> dict[str, Any]:
    return {
        "created_at": datetime.now(timezone.utc).isoformat(),
        "dataset_file": str(CSV_PATH),
        "asset_file": str(ASSET_PATH),
        "raw_file_sha256": hashlib.sha256(CSV_PATH.read_bytes()).hexdigest(),
        "raw_rows": int(report["raw_rows"]),
        "clean_rows": int(report["clean_rows"]),
        "clean_sha256": frame_sha256(df),
        "split": {
            "seed": split["seed"],
            "test_size": split["test_size"],
            "n_train": split["n_train"],
            "n_test": split["n_test"],
            "train_sha256": split["train_sha256"],
            "test_sha256": split["test_sha256"],
            "train_index_sha256": split["train_index_sha256"],
            "test_index_sha256": split["test_index_sha256"],
        },
        "folds": [
            {
                "fold": f["fold"],
                "n_train": f["n_train"],
                "n_test": f["n_test"],
                "train_index_sha256": f["train_index_sha256"],
                "test_index_sha256": f["test_index_sha256"],
            }
            for f in folds
        ],
        "features": {"regression": MAIN_FEATURES, "age_proof": AGE_FEATURES},
        "columns": list(df.columns),
        "category_counts": report["kategori"],
        "missing": report["missing_setelah"],
        "cleaning": report,
        "environment": describe_environment(),
        "note": (
            "Label Mahal/Murah memakai median harga per kota pada seluruh data bersih, "
            "mengikuti database/seed.py. Label tidak dipakai sebagai fitur."
        ),
    }


def ensure_fingerprint(
    df: pd.DataFrame,
    report: dict[str, Any],
    split: dict[str, Any],
    folds: list[dict[str, Any]],
) -> dict[str, Any]:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    payload = fingerprint_payload(df, report, split, folds)
    if FINGERPRINT_PATH.exists():
        with open(FINGERPRINT_PATH, encoding="utf-8") as f:
            existing = json.load(f)
        if existing["clean_sha256"] != payload["clean_sha256"]:
            raise ValueError("fingerprint.json tidak cocok dengan data bersih saat ini.")
        if existing["split"]["train_sha256"] != payload["split"]["train_sha256"]:
            raise ValueError("fingerprint.json tidak cocok dengan split latih saat ini.")
        if existing["split"]["test_sha256"] != payload["split"]["test_sha256"]:
            raise ValueError("fingerprint.json tidak cocok dengan split uji saat ini.")
        return existing
    with open(FINGERPRINT_PATH, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, indent=2)
    return payload


def print_fingerprint(fp: dict[str, Any]) -> None:
    split = fp["split"]
    print("=== SIDIK JARI DATA ===")
    print(f"berkas dataset        : {fp['dataset_file']}")
    print(f"baris mentah          : {fp['raw_rows']:,}")
    print(f"baris bersih          : {fp['clean_rows']:,}")
    print(f"baris latih / uji     : {split['n_train']:,} / {split['n_test']:,}")
    print(f"hash baris latih      : {split['train_sha256']}")
    print(f"hash baris uji        : {split['test_sha256']}")
    print(f"hash file dataset     : {fp['raw_file_sha256']}")
    for f in fp["folds"]:
        print(f"lipatan {f['fold']} (indeks uji): {f['test_index_sha256']}")
    print("=======================", flush=True)


def load_bundle() -> tuple[pd.DataFrame, dict[str, Any], dict[str, Any], np.ndarray, np.ndarray, list[dict[str, Any]]]:
    df, report = get_dataset()
    split, train_idx, test_idx = ensure_split(df)
    folds = ensure_folds(len(train_idx))
    fp = ensure_fingerprint(df, report, split, folds)
    print_fingerprint(fp)
    return df, report, split, train_idx, test_idx, folds


def train_test_frames(
    df: pd.DataFrame, train_idx: np.ndarray, test_idx: np.ndarray
) -> tuple[pd.DataFrame, pd.DataFrame]:
    return (
        df.iloc[train_idx].reset_index(drop=True),
        df.iloc[test_idx].reset_index(drop=True),
    )


def feature_frame(df: pd.DataFrame, include_age: bool = False) -> pd.DataFrame:
    cols = AGE_FEATURES if include_age else MAIN_FEATURES
    return df[cols]


def make_preprocessor(include_age: bool = False) -> ColumnTransformer:
    numeric = NUM_FEATURES + ([AGE_FEATURE] if include_age else [])
    return ColumnTransformer(
        transformers=[
            (
                "num",
                Pipeline([
                    ("imputer", SimpleImputer(strategy="median")),
                    ("scaler", StandardScaler()),
                ]),
                numeric,
            ),
            (
                "cat",
                OneHotEncoder(handle_unknown="ignore", sparse_output=False),
                CAT_FEATURES,
            ),
        ],
        remainder="drop",
    )


def make_pipeline(estimator: Any, include_age: bool = False) -> Pipeline:
    return Pipeline([
        ("prep", make_preprocessor(include_age)),
        ("model", estimator),
    ])


def _xgb_regressor() -> Any:
    try:
        from xgboost import XGBRegressor
    except ImportError as exc:
        raise ImportError(
            "xgboost belum terpasang. Jalankan: python -m pip install xgboost"
        ) from exc
    return XGBRegressor(random_state=SEED, n_jobs=1)


def _xgb_classifier() -> Any:
    try:
        from xgboost import XGBClassifier
    except ImportError as exc:
        raise ImportError(
            "xgboost belum terpasang. Jalankan: python -m pip install xgboost"
        ) from exc
    return XGBClassifier(random_state=SEED, n_jobs=1, eval_metric="logloss")


def regression_models(include_age: bool = False) -> dict[str, Callable[[], Pipeline]]:
    return {
        "Linear Regression": lambda: make_pipeline(LinearRegression(), include_age),
        "Random Forest": lambda: make_pipeline(
            RandomForestRegressor(random_state=SEED, n_jobs=1), include_age
        ),
        "Gradient Boosting": lambda: make_pipeline(
            GradientBoostingRegressor(random_state=SEED), include_age
        ),
        "XGBoost": lambda: make_pipeline(_xgb_regressor(), include_age),
        "KNN": lambda: make_pipeline(KNeighborsRegressor(n_jobs=1), include_age),
    }


def classification_models(include_age: bool = False) -> dict[str, Callable[[], Pipeline]]:
    return {
        "Logistic Regression": lambda: make_pipeline(
            LogisticRegression(max_iter=2000, random_state=SEED), include_age
        ),
        "Random Forest": lambda: make_pipeline(
            RandomForestClassifier(random_state=SEED, n_jobs=1), include_age
        ),
        "Gradient Boosting": lambda: make_pipeline(
            GradientBoostingClassifier(random_state=SEED), include_age
        ),
        "XGBoost": lambda: make_pipeline(_xgb_classifier(), include_age),
        "KNN": lambda: make_pipeline(KNeighborsClassifier(n_jobs=1), include_age),
    }


def random_forest_regressor_factory(include_age: bool = False) -> Callable[[], Pipeline]:
    return lambda: make_pipeline(
        RandomForestRegressor(random_state=SEED, n_jobs=1), include_age
    )


def model_parameter_table(models: dict[str, Callable[[], Pipeline]]) -> pd.DataFrame:
    keys = [
        "n_estimators", "max_depth", "learning_rate", "n_neighbors", "weights",
        "C", "solver", "max_iter", "random_state", "n_jobs", "eval_metric",
    ]
    rows = []
    for name, factory in models.items():
        row = {"model": name}
        try:
            params = factory().named_steps["model"].get_params()
        except ImportError as exc:
            row["catatan"] = str(exc)
            rows.append(row)
            continue
        for key in keys:
            if key in params:
                row[key] = params[key]
        rows.append(row)
    return pd.DataFrame(rows)


def _clip_log(pred_log: Any) -> np.ndarray:
    return np.clip(np.asarray(pred_log, dtype=float), 0.0, 15.0)


def regression_metrics(y_log: Any, pred_log: Any) -> dict[str, float]:
    y_true_log = np.asarray(y_log, dtype=float)
    y_pred_log = _clip_log(pred_log)
    y_true = np.power(10.0, y_true_log)
    y_pred = np.power(10.0, y_pred_log)
    return {
        "mae_rupiah": float(mean_absolute_error(y_true, y_pred)),
        "rmse_rupiah": float(np.sqrt(mean_squared_error(y_true, y_pred))),
        "r2_log10": float(r2_score(y_true_log, y_pred_log)),
        "r2_rupiah": float(r2_score(y_true, y_pred)),
        "mape_pct": float(np.mean(np.abs((y_true - y_pred) / y_true)) * 100.0),
        "mae_log10": float(mean_absolute_error(y_true_log, y_pred_log)),
    }


def classification_metrics(y_true: Any, y_pred: Any, y_proba: Any) -> dict[str, float]:
    y_true = np.asarray(y_true, dtype=int)
    y_pred = np.asarray(y_pred, dtype=int)
    y_proba = np.asarray(y_proba, dtype=float)
    auc = np.nan
    if len(np.unique(y_true)) == 2:
        auc = float(roc_auc_score(y_true, y_proba))
    cm = confusion_matrix(y_true, y_pred, labels=[0, 1])
    tn, fp, fn, tp = cm.ravel()
    return {
        "accuracy": float(accuracy_score(y_true, y_pred)),
        "precision_macro": float(precision_score(y_true, y_pred, average="macro", zero_division=0)),
        "recall_macro": float(recall_score(y_true, y_pred, average="macro", zero_division=0)),
        "f1_macro": float(f1_score(y_true, y_pred, average="macro", zero_division=0)),
        "f1_weighted": float(f1_score(y_true, y_pred, average="weighted", zero_division=0)),
        "roc_auc": auc,
        "tn": int(tn),
        "fp": int(fp),
        "fn": int(fn),
        "tp": int(tp),
    }


def _model_size_mb(model: Any) -> float:
    with tempfile.TemporaryDirectory() as tmp:
        path = Path(tmp) / "model.joblib"
        joblib.dump(model, path, compress=0)
        return float(path.stat().st_size / (1024 * 1024))


def evaluate_holdout(
    name: str,
    factory: Callable[[], Pipeline],
    X_train: pd.DataFrame,
    y_train: pd.Series,
    X_test: pd.DataFrame,
    y_test: pd.Series,
    task: str,
    measure_size: bool = True,
) -> tuple[dict[str, Any], np.ndarray, np.ndarray | None]:
    model = factory()
    t0 = time.perf_counter()
    model.fit(X_train, y_train)
    fit_seconds = time.perf_counter() - t0
    t1 = time.perf_counter()
    pred = model.predict(X_test)
    proba = None
    if task == "klasifikasi":
        proba = model.predict_proba(X_test)[:, 1]
    predict_seconds = time.perf_counter() - t1
    size_mb = _model_size_mb(model) if measure_size else float("nan")
    metrics = (
        regression_metrics(y_test, pred)
        if task == "regresi"
        else classification_metrics(y_test, pred, proba)
    )
    row = {
        "model": name,
        "task": task,
        "n_train": int(len(X_train)),
        "n_test": int(len(X_test)),
        "fit_seconds": round(float(fit_seconds), 3),
        "predict_seconds": round(float(predict_seconds), 3),
        "model_size_mb": round(size_mb, 4),
        **metrics,
    }
    if task == "regresi":
        print(
            f"[hold-out] {name}: R2_log10={row['r2_log10']:.4f}, "
            f"MAE=Rp {row['mae_rupiah']:,.0f}, latih={row['fit_seconds']:.1f}s, "
            f"prediksi={row['predict_seconds']:.1f}s, ukuran={row['model_size_mb']:.2f} MB",
            flush=True,
        )
    else:
        print(
            f"[hold-out] {name}: akurasi={row['accuracy']:.4f}, F1_macro={row['f1_macro']:.4f}, "
            f"ROC-AUC={row['roc_auc']:.4f}, latih={row['fit_seconds']:.1f}s, "
            f"prediksi={row['predict_seconds']:.1f}s, ukuran={row['model_size_mb']:.2f} MB",
            flush=True,
        )
    del model
    gc.collect()
    return row, np.asarray(pred), proba


def evaluate_cv(
    name: str,
    factory: Callable[[], Pipeline],
    X_train: pd.DataFrame,
    y_train: pd.Series,
    folds: list[dict[str, Any]],
    task: str,
) -> tuple[pd.DataFrame, dict[str, Any]]:
    rows = []
    for fold in folds:
        train_pos = np.asarray(fold["train_pos"], dtype=int)
        test_pos = np.asarray(fold["test_pos"], dtype=int)
        model = factory()
        t0 = time.perf_counter()
        model.fit(X_train.iloc[train_pos], y_train.iloc[train_pos])
        fit_seconds = time.perf_counter() - t0
        t1 = time.perf_counter()
        pred = model.predict(X_train.iloc[test_pos])
        proba = None
        if task == "klasifikasi":
            proba = model.predict_proba(X_train.iloc[test_pos])[:, 1]
        predict_seconds = time.perf_counter() - t1
        metrics = (
            regression_metrics(y_train.iloc[test_pos], pred)
            if task == "regresi"
            else classification_metrics(y_train.iloc[test_pos], pred, proba)
        )
        rows.append({
            "fold": int(fold["fold"]),
            "fit_seconds": round(float(fit_seconds), 3),
            "predict_seconds": round(float(predict_seconds), 3),
            **metrics,
        })
        del model
        gc.collect()
        primary = (
            f"R2_log10={metrics['r2_log10']:.4f}, MAE=Rp {metrics['mae_rupiah']:,.0f}"
            if task == "regresi"
            else f"akurasi={metrics['accuracy']:.4f}, F1_macro={metrics['f1_macro']:.4f}"
        )
        print(f"[cv {name}] lipatan {fold['fold']}: {primary}", flush=True)

    folds_df = pd.DataFrame(rows)
    summary: dict[str, Any] = {
        "model": name,
        "task": task,
        "n_folds": int(len(folds_df)),
        "n_train": int(len(X_train)),
    }
    numeric_cols = [
        c for c in folds_df.columns
        if c != "fold" and pd.api.types.is_numeric_dtype(folds_df[c])
    ]
    for col in numeric_cols:
        summary[f"{col}_mean"] = float(np.nanmean(folds_df[col]))
        summary[f"{col}_std"] = float(np.nanstd(folds_df[col]))
    if task == "regresi":
        print(
            f"[cv] {name}: R2_log10={summary['r2_log10_mean']:.4f} "
            f"± {summary['r2_log10_std']:.4f}, "
            f"MAE=Rp {summary['mae_rupiah_mean']:,.0f}",
            flush=True,
        )
    else:
        print(
            f"[cv] {name}: akurasi={summary['accuracy_mean']:.4f} "
            f"± {summary['accuracy_std']:.4f}, "
            f"F1_macro={summary['f1_macro_mean']:.4f} "
            f"± {summary['f1_macro_std']:.4f}",
            flush=True,
        )
    return folds_df, summary


def choose_regression_winner(results: pd.DataFrame) -> dict[str, Any]:
    ranking = results.sort_values(
        ["r2_log10_mean", "mae_rupiah_mean", "r2_log10"],
        ascending=[False, True, False],
    ).reset_index(drop=True)
    best = ranking.iloc[0]
    return {
        "model": str(best["model"]),
        "r2_log10_holdout": float(best["r2_log10"]),
        "mae_rupiah_holdout": float(best["mae_rupiah"]),
        "r2_log10_cv": float(best["r2_log10_mean"]),
        "mae_rupiah_cv": float(best["mae_rupiah_mean"]),
        "ranking": ranking["model"].astype(str).tolist(),
        "reason": (
            f"Rata-rata R2 log10 CV tertinggi ({best['r2_log10_mean']:.4f}) "
            f"dengan MAE CV Rp {best['mae_rupiah_mean']:,.0f}; "
            f"hold-out R2 log10 {best['r2_log10']:.4f} dan MAE Rp {best['mae_rupiah']:,.0f}."
        ),
    }


def choose_classification_winner(results: pd.DataFrame) -> dict[str, Any]:
    ranking = results.sort_values(
        ["f1_macro_mean", "roc_auc_mean", "f1_macro"],
        ascending=[False, False, False],
    ).reset_index(drop=True)
    best = ranking.iloc[0]
    return {
        "model": str(best["model"]),
        "accuracy_holdout": float(best["accuracy"]),
        "f1_macro_holdout": float(best["f1_macro"]),
        "accuracy_cv": float(best["accuracy_mean"]),
        "f1_macro_cv": float(best["f1_macro_mean"]),
        "roc_auc_cv": float(best["roc_auc_mean"]),
        "ranking": ranking["model"].astype(str).tolist(),
        "reason": (
            f"Rata-rata F1-macro CV tertinggi ({best['f1_macro_mean']:.4f}), "
            f"ROC-AUC CV {best['roc_auc_mean']:.4f}; "
            f"hold-out akurasi {best['accuracy']:.4f} dan F1-macro {best['f1_macro']:.4f}."
        ),
    }


AGE_CRITERIA = {
    "min_delta_r2_holdout": 0.010,
    "min_delta_r2_cv": 0.005,
    "mae_holdout_harus_turun": True,
    "catatan": (
        "Usia dipertahankan hanya jika ketiga syarat terpenuhi. Ambang ini "
        "ditetapkan sebelum eksperimen karena usia kosong pada sebagian besar baris "
        "dan satuannya bercampur; peningkatan kecil tidak sepadan dengan risikonya."
    ),
}


def run_age_proof(
    df: pd.DataFrame,
    train_idx: np.ndarray,
    test_idx: np.ndarray,
    folds: list[dict[str, Any]],
) -> dict[str, Any]:
    train_df, test_df = train_test_frames(df, train_idx, test_idx)
    results: dict[str, Any] = {}
    for label, include_age in (("tanpa_usia", False), ("dengan_usia", True)):
        X_train = feature_frame(train_df, include_age)
        X_test = feature_frame(test_df, include_age)
        y_train = train_df[TARGET_REG]
        y_test = test_df[TARGET_REG]
        factory = random_forest_regressor_factory(include_age)
        holdout, _, _ = evaluate_holdout(
            f"Random Forest ({label})", factory, X_train, y_train, X_test, y_test,
            task="regresi", measure_size=False,
        )
        _, cv_summary = evaluate_cv(
            f"Random Forest ({label})", factory, X_train, y_train, folds, task="regresi"
        )
        results[label] = {"holdout": holdout, "cv": cv_summary}

    tanpa = results["tanpa_usia"]
    dengan = results["dengan_usia"]
    delta = {
        "r2_holdout": float(dengan["holdout"]["r2_log10"] - tanpa["holdout"]["r2_log10"]),
        "r2_cv": float(dengan["cv"]["r2_log10_mean"] - tanpa["cv"]["r2_log10_mean"]),
        "mae_rupiah_holdout": float(dengan["holdout"]["mae_rupiah"] - tanpa["holdout"]["mae_rupiah"]),
        "mae_rupiah_cv": float(dengan["cv"]["mae_rupiah_mean"] - tanpa["cv"]["mae_rupiah_mean"]),
    }
    keep = (
        delta["r2_holdout"] >= AGE_CRITERIA["min_delta_r2_holdout"]
        and delta["r2_cv"] >= AGE_CRITERIA["min_delta_r2_cv"]
        and (delta["mae_rupiah_holdout"] < 0)
    )
    result = {
        "created_at": datetime.now(timezone.utc).isoformat(),
        "criteria": AGE_CRITERIA,
        "missing_usia_pct": float(df["usia_bangunan"].isna().mean() * 100.0),
        "missing_usia_norm_pct": float(df["usia_bangunan_norm"].isna().mean() * 100.0),
        "median_usia_norm": float(df["usia_bangunan_norm"].median()),
        "results": results,
        "delta": delta,
        "keputusan": "dipertahankan" if keep else "dibuang",
        "alasan": (
            "Semua ambang terpenuhi." if keep else
            "Minimal satu ambang tidak terpenuhi; usia tidak dipakai sebagai fitur utama."
        ),
    }
    with open(OUTPUT_DIR / "age_feature_test.json", "w", encoding="utf-8") as f:
        json.dump(to_jsonable(result), f, ensure_ascii=False, indent=2)
    print(
        f"[usia] delta R2 hold-out={delta['r2_holdout']:+.4f}, "
        f"delta R2 CV={delta['r2_cv']:+.4f}, "
        f"delta MAE hold-out=Rp {delta['mae_rupiah_holdout']:+,.0f} -> {result['keputusan']}",
        flush=True,
    )
    return result


def to_jsonable(value: Any) -> Any:
    if isinstance(value, dict):
        return {str(k): to_jsonable(v) for k, v in value.items()}
    if isinstance(value, (list, tuple)):
        return [to_jsonable(v) for v in value]
    if isinstance(value, (np.integer,)):
        return int(value)
    if isinstance(value, (np.floating,)):
        return float(value)
    if isinstance(value, (np.ndarray,)):
        return value.tolist()
    if isinstance(value, (pd.Timestamp,)):
        return value.isoformat()
    if isinstance(value, float) and np.isnan(value):
        return None
    return value


def save_json(name: str, payload: Any) -> Path:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / name
    with open(path, "w", encoding="utf-8") as f:
        json.dump(to_jsonable(payload), f, ensure_ascii=False, indent=2)
    print(f"[tulis] {path}", flush=True)
    return path


def save_csv(name: str, df: pd.DataFrame) -> Path:
    OUTPUT_DIR.mkdir(parents=True, exist_ok=True)
    path = OUTPUT_DIR / name
    df.to_csv(path, index=False)
    print(f"[tulis] {path}", flush=True)
    return path


def read_csv(name: str) -> pd.DataFrame:
    return pd.read_csv(OUTPUT_DIR / name)


def read_json(name: str) -> dict[str, Any]:
    with open(OUTPUT_DIR / name, encoding="utf-8") as f:
        return json.load(f)

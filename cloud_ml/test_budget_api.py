"""Regresi kontrak budget melalui endpoint Flask tanpa artefak model besar."""

import importlib.util
from pathlib import Path

import joblib
import numpy as np
import pytest


class PriceModel:
    def predict(self, frame):
        harga = (400_000_000 + frame["luas_m2"].to_numpy() * 1_000_000
                 + frame["jumlah_kamar"].to_numpy() * 20_000_000)
        return np.log10(harga)


class CategoryModel:
    def predict(self, frame):
        return np.array(["Murah"] * len(frame))

    def predict_proba(self, frame):
        return np.tile([0.8, 0.2], (len(frame), 1))


@pytest.fixture
def api(monkeypatch):
    with monkeypatch.context() as loader:
        loader.setattr(joblib, "load", lambda path: (
            PriceModel() if "price_regression" in path else CategoryModel()))
        spec = importlib.util.spec_from_file_location(
            "budget_cloud_app", Path(__file__).with_name("app.py"))
        module = importlib.util.module_from_spec(spec)
        spec.loader.exec_module(module)
    module.app.config.update(TESTING=True)
    monkeypatch.setattr(module, "PROFIL_KOTA", {"Bekasi": {
        "provinsi": "Jawa Barat", "model_lokasi": "Bekasi", "n": 200,
        "median_luas_m2": 120, "median_luas_bangunan": 80,
        "median_kamar": 3, "median_kamar_mandi": 2,
    }})
    monkeypatch.setattr(module, "CAKUPAN", {"Bekasi": 200})
    return module


def post(api, **values):
    return api.app.test_client().post("/recommend-budget", json={
        "budget": 500_000_000, "lokasi": "Bekasi", **values,
    })


def test_optional_specs_are_preserved_within_reasonable_limits(api):
    response = post(api, luas_m2=120.5, luas_bangunan=80.25,
                    jumlah_kamar=8, jumlah_kamar_mandi=6)
    assert response.status_code == 200
    result = response.get_json()
    assert result["mode"] == "tepat"
    assert result["prediksi"]["spesifikasi"] == {
        "luas_m2": 120.5, "luas_bangunan": 80.25,
        "jumlah_kamar": 8, "jumlah_kamar_mandi": 6,
    }


@pytest.mark.parametrize("field,value", [
    ("luas_m2", 9.9), ("luas_m2", 2000.1),
    ("luas_bangunan", 9.9), ("luas_bangunan", 2000.1),
    ("jumlah_kamar", 9), ("jumlah_kamar_mandi", 7),
])
def test_out_of_range_optional_specs_are_rejected(api, field, value):
    response = post(api, **{field: value})
    assert response.status_code == 400
    assert "rentang wajar" in response.get_json()["error"]


def test_partial_specs_use_city_medians_and_price_independent_of_budget(api):
    first = post(api, jumlah_kamar=5).get_json()["prediksi"]
    second = post(api, budget=900_000_000, jumlah_kamar=5).get_json()["prediksi"]
    assert first["spesifikasi"] == second["spesifikasi"] == {
        "luas_m2": 120, "luas_bangunan": 80,
        "jumlah_kamar": 5, "jumlah_kamar_mandi": 2,
    }
    assert first["estimasi_harga_rupiah"] == second["estimasi_harga_rupiah"]
    assert first["posisi"] == "di_atas"
    assert second["posisi"] == "di_bawah"


@pytest.mark.parametrize("budget,position,description", [
    (557_000_001, "di_atas", "Budget kurang Rp 2.999.999"),
    (563_000_001, "di_bawah", "Sisa budget Rp 3.000.001"),
    (560_000_000, "sesuai", "Sesuai budget"),
])
def test_difference_uses_returned_estimate_and_shows_even_small_gap(
        api, budget, position, description):
    result = post(api, budget=budget, luas_m2=100).get_json()
    prediction = result["prediksi"]
    assert prediction["estimasi_harga_rupiah"] == 560_000_000
    assert prediction["selisih"] == prediction["estimasi_harga_rupiah"] - budget
    assert prediction["selisih_persen"] == round(prediction["selisih"] / budget * 100, 2)
    assert prediction["posisi"] == position
    assert prediction["selisih_string"] == description


@pytest.mark.parametrize("field,value", [
    ("budget", None), ("budget", "NaN"), ("budget", "inf"),
    ("budget", True), ("budget", 0), ("budget", -1),
    ("budget", 1e16), ("budget", []),
    ("lokasi", None), ("lokasi", " "), ("lokasi", True), ("lokasi", []),
    ("luas_m2", 0), ("luas_m2", -1), ("luas_m2", "NaN"),
    ("luas_bangunan", "inf"), ("luas_bangunan", 0),
    ("jumlah_kamar", 2.5), ("jumlah_kamar", 0),
    ("jumlah_kamar_mandi", True), ("jumlah_kamar_mandi", "NaN"),
])
def test_invalid_inputs_are_rejected_as_400(api, field, value):
    response = post(api, **{field: value})
    assert response.status_code == 400
    assert response.get_json()["error"]


@pytest.mark.parametrize("payload", [None, [], [1], "budget", 123, True])
def test_non_object_json_is_rejected(api, payload):
    response = api.app.test_client().post("/recommend-budget", json=payload)
    assert response.status_code == 400


def test_blank_optional_fields_keep_recommendation_mode(api):
    result = post(api, luas_m2=None, jumlah_kamar="").get_json()
    assert result["mode"] == "rekomendasi"
    assert result["opsi"]
    assert "prediksi" not in result


def test_recommendation_checks_non_monotonic_prices(api, monkeypatch):
    class NonMonotonicModel:
        def predict(self, frame):
            # Luas 40 m² cocok dengan budget, meski harga tengah grid lebih tinggi.
            return np.log10(np.where(frame["luas_m2"] == 40,
                                     500_000_000, 900_000_000))

    monkeypatch.setattr(api, "reg_model", NonMonotonicModel())
    result = post(api).get_json()
    assert len(result["opsi"]) == 1
    assert result["opsi"][0]["spesifikasi"]["luas_m2"] == 40
    assert result["opsi"][0]["selisih"] == 0


@pytest.mark.parametrize("budget", [1, 10_000_000_000_000])
def test_outlying_budget_keeps_actual_differences_and_truthful_labels(api, budget):
    result = post(api, budget=budget).get_json()
    assert 1 <= len(result["opsi"]) <= 3
    for option in result["opsi"]:
        assert option["selisih"] == option["estimasi_harga_rupiah"] - budget
        assert option["label"] == (
            "Di atas budget" if option["selisih"] > 0 else "Di bawah budget")
        assert "_harga" not in option


def test_unknown_city_returns_coverage_warning(api):
    result = post(api, lokasi="Wilayah tanpa data", jumlah_kamar=2).get_json()
    assert result["cukup_data"] is False
    assert result["peringatan"]
    assert result["profil"]["n"] == 0


def test_usia_bangunan_diabaikan(api):
    """Field lama tetap diterima tetapi bukan bagian kontrak lagi."""
    result = post(api, usia_bangunan=-1, jumlah_kamar=2).get_json()
    assert result["mode"] == "tepat"
    assert "usia_bangunan" not in result["prediksi"]["spesifikasi"]


def test_existing_prediction_endpoint_keeps_response_contract(api):
    response = api.app.test_client().post("/predict", json={
        "luas_m2": 100, "jumlah_kamar": 3, "jumlah_kamar_mandi": 2,
        "lokasi": "Bekasi",
    })
    assert response.status_code == 200
    result = response.get_json()
    assert result["estimasi_harga_rupiah"] == 560_000_000
    assert result["kategori_harga"] == "Murah"
    assert result["cukup_data"] is True
    assert "rentang_bawah" in result and "rentang_atas" in result

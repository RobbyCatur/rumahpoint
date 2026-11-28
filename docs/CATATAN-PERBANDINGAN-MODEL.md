# Catatan Perbandingan Model

Catatan metodologis untuk tabel perbandingan di halaman `/dokumentasi`, bagian
"Mengapa Random Forest". Angka hasilnya ada di `ml/perbandingan_model.json`;
berkas ini hanya menjelaskan cara membacanya dan alasan tiap model ikut diuji.

## Cara perbandingan dibuat

- Skrip: `ml/perbandingan.py` (tiga tahap: `inti`, `svm`, `knn`, lalu `--gabung`).
- Split: `train_test_split(test_size=0.2, random_state=42)` pada 64.483 baris
  setelah baris mustahil disaring, sehingga 51.586 latih dan 12.897 uji.
  Partisi ini sama dengan yang dipakai model produksi pasca-reseed 12 Nov 2026;
  Random Forest yang dibandingkan menghasilkan R² yang sama dengan
  `ml/metrics.json`.
- Fitur dan praproses sama untuk semua model: lima fitur numerik plus OneHot
  `lokasi`, target regresi `log10(harga)`.
- Lingkungan: Python dan sklearn 1.9.0, tercatat di `ml/perbandingan_model.json`.
- Perbandingan tidak menyentuh `cloud_ml/model/` dan tidak mengganti model
  produksi. Model yang melayani aplikasi tetap konfigurasi Random Forest 300
  pohon di `cloud_ml/model/price_regression.joblib` dan
  `cloud_ml/model/kategori_classifier.joblib`.

## Alasan tiap model ikut diuji

| Model | Tugas | Alasan ikut diuji |
| --- | --- | --- |
| Dummy | klasifikasi | Garis bawah: selalu menebak kelas terbanyak. Model lain harus mengalahkan angka ini untuk dianggap berguna. |
| LinearRegression | regresi | Baseline linear tanpa penskalaan. Menguji apakah hubungan harga dan fitur bisa ditangkap model linier. |
| DecisionTree | klasifikasi | Ablasi satu pohon, untuk menunjukkan peran ansambel dibanding pohon tunggal. |
| GaussianNB | klasifikasi | Model probabilistik sederhana dari jobsheet. Menguji asumsi normalitas pada OneHot padat (`sparse_threshold=0`). |
| SVR (RBF) | regresi | Model kernel dari jobsheet. Memakai subsampel 10.000 latih / 2.000 uji dan `StandardScaler` di dalam pipeline untuk fitur numerik. |
| SVC (RBF) | klasifikasi | Pasangan klasifikasi dari SVR. Memakai subsampel 10.000 latih / 2.000 uji dan `StandardScaler` di dalam pipeline. |
| KNeighborsClassifier | klasifikasi | Model jarak dari jobsheet. Memakai subsampel 5.000 latih / 2.000 uji; ratusan kolom OneHot membuat jarak didominasi kota, dan skala penuh tidak layak secara komputasi. |
| RandomForest (regresi) | regresi | Konfigurasi produksi, dilatih ulang pada split bersih agar sebanding dengan kandidat lain. |
| RandomForest (klasifikasi) | klasifikasi | Konfigurasi produksi, dilatih ulang pada split bersih agar sebanding dengan kandidat lain. |

## Catatan keadilan

- Semua model memakai split dan praproses yang sama.
- SVR, SVC, dan KNN memakai subsampel karena skala penuh tidak layak secara
  komputasi. Jumlah baris latih tercantum di tabel, dan waktu latih ketiganya
  tidak bisa dibandingkan langsung dengan model yang dilatih pada 51.586 baris.
- Random Forest yang dibandingkan adalah konfigurasi produksi 300 pohon, bukan
  versi yang dinaikkan demi memenangkan perbandingan.
- Hasil perbandingan tidak mengganti model produksi.

## Cara menjalankan ulang

```bash
python ml/perbandingan.py --stage inti
python ml/perbandingan.py --stage svm
python ml/perbandingan.py --stage knn
python ml/perbandingan.py --gabung
```

Hasil tiap tahap disimpan di `tmp/dok_eval/perbandingan_parts/`, lalu digabung
ke `ml/perbandingan_model.json`. Setelah itu jalankan `python ml/laporan.py`
supaya `web/static/dokumentasi/dokumentasi.json` dan grafiknya ikut diperbarui.

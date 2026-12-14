import '../../prediction/domain/client_id.dart';
import '../../prediction/domain/entities/prediction.dart';
import 'entities/budget_result.dart';

/// Jendela waktu penggabungan: menekan "Cari" dua kali dengan isian sama
/// dalam waktu dekat tidak menambah entri riwayat baru.
const durasiGabungBudget = Duration(seconds: 60);

/// Pilih satu [BudgetPrediction] yang mewakili hasil rekomendasi.
///
/// Mode `tepat` sudah pasti satu prediksi. Pada mode rekomendasi, prioritas
/// pertama opsi yang pas dengan budget; bila tidak ada, opsi dengan selisih
/// absolut terkecil (seri dimenangkan harga yang lebih murah).
BudgetPrediction? pilihPrediksiBudget(BudgetResult result) {
  if (result.prediksi != null) return result.prediksi;
  if (result.opsi.isEmpty) return null;
  for (final opsi in result.opsi) {
    if (opsi.posisi == 'sesuai') return opsi;
  }
  return result.opsi.reduce((a, b) {
    final da = a.selisih.abs();
    final db = b.selisih.abs();
    if (da != db) return da < db ? a : b;
    return a.estimasiHarga <= b.estimasiHarga ? a : b;
  });
}

/// Ubah hasil rekomendasi budget menjadi entri riwayat berbentuk [Prediction].
///
/// Satu pencarian = satu entri. Mengembalikan null bila hasil tidak memuat
/// angka yang bisa disimpan (mis. respons tanpa opsi).
Prediction? predictionDariBudget(BudgetResult result, {DateTime? sekarang}) {
  final prediksi = pilihPrediksiBudget(result);
  if (prediksi == null) return null;
  final spesifikasi = prediksi.spesifikasi;
  final usia = spesifikasi.usiaBangunan;
  return Prediction(
    clientId: generateClientId(),
    luasM2: spesifikasi.luasM2,
    luasBangunan: spesifikasi.luasBangunan,
    jumlahKamar: spesifikasi.jumlahKamar,
    jumlahKamarMandi: spesifikasi.jumlahKamarMandi,
    usiaBangunan: usia,
    kondisi: usia == 0 ? 'Baru' : 'Bekas',
    lokasi: result.lokasi,
    provinsi: result.provinsi,
    lokasiDidukung: result.cukupData,
    estimasiHarga: prediksi.estimasiHarga,
    estimasiString: prediksi.estimasiString,
    // Cloud tidak mengirim rentang untuk rekomendasi budget; UI dan teks
    // bagikan sudah menyembunyikan baris rentang saat nilainya kosong.
    rentangBawah: '',
    rentangAtas: '',
    kategori: prediksi.kategori,
    confidence: prediksi.confidence,
    createdAt: sekarang ?? DateTime.now(),
    sumber: 'budget',
    budget: result.budget,
  );
}

/// True bila [baru] duplikat dari entri terakhir di [history].
///
/// Dibandingkan pada isi yang terlihat user (lokasi, spesifikasi, budget,
/// harga) plus jarak waktu, supaya pencarian yang diulang cepat tidak
/// mengotori riwayat.
bool duplikatEntriBudget(
  List<Prediction> history,
  Prediction baru, {
  DateTime? sekarang,
}) {
  if (history.isEmpty) return false;
  final akhir = history.last;
  if (!akhir.dariBudget || akhir.budget != baru.budget) return false;
  if (akhir.lokasi != baru.lokasi) return false;
  if (akhir.luasM2 != baru.luasM2) return false;
  if (akhir.luasBangunan != baru.luasBangunan) return false;
  if (akhir.jumlahKamar != baru.jumlahKamar) return false;
  if (akhir.jumlahKamarMandi != baru.jumlahKamarMandi) return false;
  if (akhir.usiaBangunan != baru.usiaBangunan) return false;
  if (akhir.estimasiHarga != baru.estimasiHarga) return false;
  final acuan = sekarang ?? baru.createdAt;
  final jarak = acuan.difference(akhir.createdAt).abs();
  return jarak <= durasiGabungBudget;
}

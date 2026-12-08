/// Entity murni hasil rekomendasi budget. Tanpa Dio/Flutter/JSON.
class BudgetSpecification {
  const BudgetSpecification({
    required this.luasM2,
    required this.luasBangunan,
    required this.jumlahKamar,
    required this.jumlahKamarMandi,
    required this.usiaBangunan,
  });

  final double luasM2;
  final double luasBangunan;
  final int jumlahKamar;
  final int jumlahKamarMandi;
  final int usiaBangunan;
}

class BudgetPrediction {
  const BudgetPrediction({
    required this.estimasiHarga,
    required this.estimasiString,
    required this.kategori,
    required this.confidence,
    required this.selisih,
    required this.selisihString,
    required this.posisi,
    required this.spesifikasi,
    this.selisihPersen = 0,
    this.label,
  });

  final int estimasiHarga;
  final String estimasiString;
  final String kategori;
  final double confidence;

  /// Harga prediksi dikurangi budget. Positif = di atas budget.
  final int selisih;
  final String selisihString;
  final double selisihPersen;

  /// 'di_atas' | 'di_bawah' | 'sesuai'
  final String posisi;
  final BudgetSpecification spesifikasi;

  /// Hanya untuk mode rekomendasi: Hemat / Sesuai budget / Sedikit di atas.
  final String? label;
}

class BudgetProfile {
  const BudgetProfile({
    required this.n,
    this.medianLuasM2,
    this.medianLuasBangunan,
    this.medianKamar,
    this.medianKamarMandi,
    this.medianHarga,
    this.medianHargaPerM2,
  });

  final int n;
  final double? medianLuasM2;
  final double? medianLuasBangunan;
  final int? medianKamar;
  final int? medianKamarMandi;
  final double? medianHarga;
  final double? medianHargaPerM2;
}

class BudgetResult {
  const BudgetResult({
    required this.mode,
    required this.budget,
    required this.budgetString,
    required this.lokasi,
    required this.provinsi,
    required this.cukupData,
    required this.profil,
    this.peringatan,
    this.prediksi,
    this.opsi = const [],
  });

  /// 'tepat' bila user mengisi minimal satu detail opsional.
  final String mode;
  final int budget;
  final String budgetString;
  final String lokasi;
  final String provinsi;
  final bool cukupData;
  final String? peringatan;
  final BudgetProfile profil;
  final BudgetPrediction? prediksi;
  final List<BudgetPrediction> opsi;

  bool get modeTepat => mode == 'tepat';
}

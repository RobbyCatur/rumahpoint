import '../../domain/entities/budget_result.dart';

class BudgetResultModel {
  const BudgetResultModel._();

  static BudgetResult fromApiJson(Map<String, dynamic> json) {
    final profil = Map<String, dynamic>.from(
      (json['profil'] as Map?) ?? const {},
    );
    final prediksi = json['prediksi'];
    final opsi = (json['opsi'] as List?) ?? const [];

    return BudgetResult(
      mode: json['mode']?.toString() ?? 'rekomendasi',
      budget: (json['budget'] as num?)?.toInt() ?? 0,
      budgetString: json['budget_string']?.toString() ?? '',
      lokasi: json['lokasi']?.toString() ?? '',
      provinsi: json['provinsi']?.toString() ?? '',
      cukupData: json['cukup_data'] == true,
      peringatan: json['peringatan']?.toString(),
      profil: BudgetProfile(
        n: (profil['n'] as num?)?.toInt() ?? 0,
        medianLuasM2: (profil['median_luas_m2'] as num?)?.toDouble(),
        medianLuasBangunan: (profil['median_luas_bangunan'] as num?)
            ?.toDouble(),
        medianKamar: (profil['median_kamar'] as num?)?.toInt(),
        medianKamarMandi: (profil['median_kamar_mandi'] as num?)?.toInt(),
        medianHarga: (profil['median_harga'] as num?)?.toDouble(),
        medianHargaPerM2: (profil['median_harga_per_m2'] as num?)?.toDouble(),
      ),
      prediksi: prediksi is Map
          ? _prediction(Map<String, dynamic>.from(prediksi))
          : null,
      opsi: [
        for (final item in opsi)
          if (item is Map) _prediction(Map<String, dynamic>.from(item)),
      ],
    );
  }

  static BudgetPrediction _prediction(Map<String, dynamic> json) {
    final spesifikasi = Map<String, dynamic>.from(
      (json['spesifikasi'] as Map?) ?? const {},
    );
    return BudgetPrediction(
      estimasiHarga: (json['estimasi_harga_rupiah'] as num?)?.toInt() ?? 0,
      estimasiString: json['estimasi_harga_string']?.toString() ?? '',
      kategori: json['kategori_harga']?.toString() ?? '',
      confidence: (json['confidence'] as num?)?.toDouble() ?? 0,
      selisih: (json['selisih'] as num?)?.toInt() ?? 0,
      selisihString: json['selisih_string']?.toString() ?? '',
      selisihPersen: (json['selisih_persen'] as num?)?.toDouble() ?? 0,
      posisi: json['posisi']?.toString() ?? 'sesuai',
      label: json['label']?.toString(),
      spesifikasi: BudgetSpecification(
        luasM2: (spesifikasi['luas_m2'] as num?)?.toDouble() ?? 0,
        luasBangunan: (spesifikasi['luas_bangunan'] as num?)?.toDouble() ?? 0,
        jumlahKamar: (spesifikasi['jumlah_kamar'] as num?)?.toInt() ?? 0,
        jumlahKamarMandi:
            (spesifikasi['jumlah_kamar_mandi'] as num?)?.toInt() ?? 0,
        usiaBangunan: (spesifikasi['usia_bangunan'] as num?)?.toInt() ?? 0,
      ),
    );
  }
}

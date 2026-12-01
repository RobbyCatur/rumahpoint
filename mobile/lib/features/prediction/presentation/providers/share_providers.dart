import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/services/result_share_service.dart';

/// Layanan bagikan/simpan gambar hasil prediksi.
///
/// Satu titik override saat test supaya tidak ada plugin asli yang dipanggil.
final resultShareServiceProvider = Provider<ResultShareService>((ref) {
  return const ResultShareService();
});

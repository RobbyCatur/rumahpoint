import 'package:dio/dio.dart';

import '../../../../core/api_config.dart';

/// Akses HTTP ke cloud ML (`POST /predict`). Hanya data layer yang boleh
/// menyentuh Dio.
class PredictionRemoteDatasource {
  PredictionRemoteDatasource({Dio? dio, String? baseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? mlBaseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 20),
              contentType: Headers.jsonContentType,
            ),
          );

  final Dio _dio;

  /// Kembalikan map respons mentah (sudah termasuk echo `input`).
  Future<Map<String, dynamic>> predict({
    required double luasM2,
    required double luasBangunan,
    required int jumlahKamar,
    required int jumlahKamarMandi,
    required String lokasi,
  }) async {
    final resp = await _dio.post(
      '/predict',
      data: {
        'luas_m2': luasM2,
        'luas_bangunan': luasBangunan,
        'jumlah_kamar': jumlahKamar,
        'jumlah_kamar_mandi': jumlahKamarMandi,
        'lokasi': lokasi,
      },
    );
    return Map<String, dynamic>.from(resp.data as Map);
  }
}

import 'package:dio/dio.dart';

import '../../../../core/api_config.dart';

/// Akses HTTP ke cloud ML (`POST /recommend-budget`).
class BudgetRemoteDatasource {
  BudgetRemoteDatasource({Dio? dio, String? baseUrl})
    : _dio =
          dio ??
          Dio(
            BaseOptions(
              baseUrl: baseUrl ?? mlBaseUrl,
              connectTimeout: const Duration(seconds: 15),
              receiveTimeout: const Duration(seconds: 30),
              contentType: Headers.jsonContentType,
            ),
          );

  final Dio _dio;

  Future<Map<String, dynamic>> recommend({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  }) async {
    final body = <String, dynamic>{'budget': budget, 'lokasi': lokasi};
    if (luasM2 != null) body['luas_m2'] = luasM2;
    if (luasBangunan != null) body['luas_bangunan'] = luasBangunan;
    if (jumlahKamar != null) body['jumlah_kamar'] = jumlahKamar;
    if (jumlahKamarMandi != null) body['jumlah_kamar_mandi'] = jumlahKamarMandi;
    if (usiaBangunan != null) body['usia_bangunan'] = usiaBangunan;

    final resp = await _dio.post('/recommend-budget', data: body);
    return Map<String, dynamic>.from(resp.data as Map);
  }
}

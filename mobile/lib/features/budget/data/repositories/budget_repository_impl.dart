import 'package:dio/dio.dart';

import '../../../../core/failures.dart';
import '../../domain/entities/budget_result.dart';
import '../../domain/repositories/budget_repository.dart';
import '../datasources/budget_remote_datasource.dart';
import '../models/budget_result_model.dart';

class BudgetRepositoryImpl implements BudgetRepository {
  BudgetRepositoryImpl(this._remote);

  final BudgetRemoteDatasource _remote;

  @override
  Future<({BudgetResult? result, Failure? failure})> recommend({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  }) async {
    try {
      final data = await _remote.recommend(
        budget: budget,
        lokasi: lokasi,
        luasM2: luasM2,
        luasBangunan: luasBangunan,
        jumlahKamar: jumlahKamar,
        jumlahKamarMandi: jumlahKamarMandi,
        usiaBangunan: usiaBangunan,
      );
      return (result: BudgetResultModel.fromApiJson(data), failure: null);
    } on DioException catch (e) {
      return (result: null, failure: NetworkFailure(_pesan(e)));
    } catch (_) {
      return (
        result: null,
        failure: const NetworkFailure(
          'Rekomendasi belum berhasil diproses. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }

  String _pesan(DioException e) {
    final status = e.response?.statusCode;
    if (status == 404 || status == 405) {
      return 'Fitur pencarian budget belum tersedia sementara. Coba lagi nanti.';
    }
    if (status != null && status >= 500) {
      return 'Layanan rekomendasi sedang bermasalah. Coba lagi nanti.';
    }
    final body = e.response?.data;
    if (body is Map && body['error'] is String) {
      return body['error'] as String;
    }
    if (e.type == DioExceptionType.connectionTimeout ||
        e.type == DioExceptionType.receiveTimeout ||
        e.type == DioExceptionType.sendTimeout) {
      return 'Layanan rekomendasi terlalu lama merespons. Coba lagi.';
    }
    if (e.type == DioExceptionType.connectionError) {
      return 'Tidak bisa menghubungi layanan rekomendasi. '
          'Periksa koneksi lalu coba lagi.';
    }
    return 'Rekomendasi belum berhasil diproses. Coba lagi nanti.';
  }
}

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
      final pesanServer = e.response?.data is Map
          ? (e.response!.data as Map)['error']?.toString()
          : null;
      return (
        result: null,
        failure: NetworkFailure(
          pesanServer ??
              'Tidak bisa menghubungi layanan rekomendasi. Periksa koneksi '
                  'internetmu, lalu coba lagi.',
        ),
      );
    } catch (_) {
      return (
        result: null,
        failure: const NetworkFailure(
          'Rekomendasi belum berhasil diproses. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }
}

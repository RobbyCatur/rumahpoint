import '../../../../core/failures.dart';
import '../entities/budget_result.dart';

abstract class BudgetRepository {
  Future<({BudgetResult? result, Failure? failure})> recommend({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  });
}

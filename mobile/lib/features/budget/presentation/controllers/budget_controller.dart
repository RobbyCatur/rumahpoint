import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/budget_result.dart';
import '../../domain/repositories/budget_repository.dart';

class BudgetController extends StateNotifier<BudgetState> {
  BudgetController(this._repository) : super(const BudgetState());

  final BudgetRepository _repository;

  Future<void> cari({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  }) async {
    if (state.loading) return;
    state = const BudgetState(loading: true);
    final hasil = await _repository.recommend(
      budget: budget,
      lokasi: lokasi,
      luasM2: luasM2,
      luasBangunan: luasBangunan,
      jumlahKamar: jumlahKamar,
      jumlahKamarMandi: jumlahKamarMandi,
      usiaBangunan: usiaBangunan,
    );
    if (!mounted) return;
    if (hasil.failure != null || hasil.result == null) {
      state = BudgetState(error: hasil.failure?.message);
      return;
    }
    state = BudgetState(result: hasil.result);
  }

  void reset() {
    state = const BudgetState();
  }
}

class BudgetState {
  const BudgetState({this.loading = false, this.result, this.error});

  final bool loading;
  final BudgetResult? result;
  final String? error;
}

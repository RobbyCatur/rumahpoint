import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/account_scope.dart';

import '../../../prediction/presentation/providers/prediction_providers.dart';
import '../../data/datasources/budget_remote_datasource.dart';
import '../../data/repositories/budget_repository_impl.dart';
import '../../domain/budget_history.dart';
import '../../domain/entities/budget_result.dart';
import '../../domain/repositories/budget_repository.dart';
import '../controllers/budget_controller.dart';

final budgetRemoteDatasourceProvider = Provider<BudgetRemoteDatasource>((ref) {
  return BudgetRemoteDatasource();
});

final budgetRepositoryProvider = Provider<BudgetRepository>((ref) {
  return BudgetRepositoryImpl(ref.watch(budgetRemoteDatasourceProvider));
});

final budgetControllerProvider =
    StateNotifierProvider<BudgetController, BudgetState>((ref) {
      ref.watch(accountScopeProvider);
      return BudgetController(
        ref.watch(budgetRepositoryProvider),
        onHasil: (hasil) => _catatRiwayat(ref, hasil),
      );
    });

/// Rekomendasi budget ikut masuk riwayat yang sama dengan prediksi, supaya
/// bisa difilter, dibuka ulang, dan dibagikan seperti hasil "Cek harga rumah".
Future<void> _catatRiwayat(Ref ref, BudgetResult hasil) async {
  final entri = predictionDariBudget(hasil);
  if (entri == null) return;
  final controller = ref.read(predictionControllerProvider.notifier);
  try {
    await controller.loadHistory();
    final riwayat = ref.read(predictionControllerProvider).history;
    if (duplikatEntriBudget(riwayat, entri)) return;
    await controller.simpanRiwayat(entri);
  } catch (_) {
    // Riwayat bersifat tambahan: kegagalan mencatat tidak boleh menggagalkan
    // hasil rekomendasi yang sudah tampil di layar.
  }
}

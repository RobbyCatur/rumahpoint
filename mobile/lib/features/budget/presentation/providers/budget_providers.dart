import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/account_scope.dart';

import '../../data/datasources/budget_remote_datasource.dart';
import '../../data/repositories/budget_repository_impl.dart';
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
      return BudgetController(ref.watch(budgetRepositoryProvider));
    });

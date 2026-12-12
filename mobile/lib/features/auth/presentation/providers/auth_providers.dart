import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/account_scope.dart';
import '../../../../core/storage_providers.dart';
import '../../data/datasources/auth_remote_datasource.dart';
import '../../data/repositories/auth_repository_impl.dart';
import '../../data/services/account_sync_service.dart';
import '../../data/services/google_sign_in_service.dart';
import '../../domain/repositories/auth_repository.dart';
import '../../domain/repositories/session_access.dart';
import '../controllers/auth_controller.dart';

/// Wiring DI fitur auth — satu-satunya tempat implementasi dibuat.

final authRemoteDatasourceProvider = Provider<AuthRemoteDatasource>((ref) {
  return AuthRemoteDatasource();
});

final googleSignInServiceProvider = Provider<GoogleSignInService>((ref) {
  return GoogleSignInService();
});

final authRepositoryProvider = Provider<AuthRepository>((ref) {
  return AuthRepositoryImpl(
    ref.watch(authRemoteDatasourceProvider),
    ref.watch(secureStorageProvider),
    ref.watch(googleSignInServiceProvider),
  );
});

final authControllerProvider =
    StateNotifierProvider<AuthController, AuthState>((ref) {
  return AuthController(ref.watch(authRepositoryProvider));
});

final sessionAccessProvider = Provider<SessionAccess>((ref) {
  final repository = ref.watch(authRepositoryProvider);
  if (repository is SessionAccess) {
    return repository as SessionAccess;
  }
  return const NullSessionAccess();
});

final accountSyncProvider = Provider<AccountSyncService>((ref) {
  final scope = ref.watch(accountScopeProvider);
  return AccountSyncService(accountScope: scope, sessions: ref.watch(sessionAccessProvider));
});

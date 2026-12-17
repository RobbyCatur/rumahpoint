import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/account_scope.dart';

import '../../../../core/failures.dart';
import '../../../../core/storage_keys.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/repositories/user_repository_impl.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/user_repository.dart';

/// Wiring DI untuk fitur user — satu-satunya tempat 'new' implementasi.

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return UserRepositoryImpl(
    accountScope: ref.watch(accountScopeProvider),
    sync: ref.watch(accountSyncProvider),
  );
});

/// Profil = identitas dari sesi auth + foto lokal. Provider ikut berubah saat
/// login/logout karena membaca [authControllerProvider].
class UserNotifier extends StateNotifier<AsyncValue<User?>> {
  UserNotifier(this._repository, User? initial)
    : super(AsyncValue.data(initial)) {
    if (initial != null) _muatFoto(initial);
  }

  final UserRepository _repository;
  int _photoRevision = 0;

  Future<void> _muatFoto(User user) async {
    final revision = _photoRevision;
    final foto = await _repository.getProfilePhoto();
    if (!mounted || revision != _photoRevision || foto == null) return;
    final sekarang = state.value;
    if (sekarang == null) return;
    state = AsyncValue.data(
      User(
        id: sekarang.id,
        nama: sekarang.nama,
        email: sekarang.email,
        avatarBase64: foto,
      ),
    );
  }

  void syncAuthUser(User? next) {
    if (!mounted) return;
    if (next == null) {
      _photoRevision++;
      state = const AsyncValue.data(null);
      return;
    }
    final current = state.value;
    state = AsyncValue.data(
      User(
        id: next.id,
        nama: next.nama,
        email: next.email,
        avatarBase64: current?.avatarBase64,
      ),
    );
    if (current == null) {
      _muatFoto(next);
    }
  }

  Future<Failure?> updateProfilePhoto(String? avatarBase64) async {
    if (!mounted) return const LocalFailure('Sesi akun sudah berubah.');
    _photoRevision++;
    final failure = await _repository.updateProfilePhoto(avatarBase64);
    if (!mounted || failure != null) return failure;

    final user = state.value;
    if (user != null) {
      state = AsyncValue.data(
        User(
          id: user.id,
          nama: user.nama,
          email: user.email,
          avatarBase64: avatarBase64,
        ),
      );
    }
    return null;
  }
}

final userProvider =
    StateNotifierProvider.autoDispose<UserNotifier, AsyncValue<User?>>((ref) {
      ref.watch(accountScopeProvider);
      final repository = ref.watch(userRepositoryProvider);
      final initial = ref.read(authControllerProvider).user;
      final notifier = UserNotifier(repository, initial);
      ref.listen<User?>(
        authControllerProvider.select((s) => s.user),
        (_, next) => notifier.syncAuthUser(next),
      );
      return notifier;
    });

/// Prioritas lokasi GPS untuk form prediksi, disimpan lokal dan di-reset saat
/// akun berganti (perangkat dipakai bersama tidak mewarisi pilihan akun lain).
class GpsPriorityNotifier extends StateNotifier<bool> {
  GpsPriorityNotifier({bool? initial}) : super(initial ?? false) {
    if (initial == null) _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getBool(StorageKeys.gpsPriority);
      if (!mounted || saved == null) return;
      state = saved;
    } catch (_) {}
  }

  Future<void> setPriority(bool value) async {
    state = value;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(StorageKeys.gpsPriority, value);
    } catch (_) {}
  }
}

final gpsPriorityProvider =
    StateNotifierProvider<GpsPriorityNotifier, bool>((ref) {
  ref.watch(accountScopeProvider);
  return GpsPriorityNotifier();
});

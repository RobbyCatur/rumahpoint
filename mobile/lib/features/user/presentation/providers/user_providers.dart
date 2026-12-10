import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/failures.dart';
import '../../../../core/storage_keys.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../data/repositories/user_repository_impl.dart';
import '../../domain/entities/user.dart';
import '../../domain/repositories/user_repository.dart';

/// Wiring DI untuk fitur user — satu-satunya tempat 'new' implementasi.

final userRepositoryProvider = Provider<UserRepository>((ref) {
  return const UserRepositoryImpl();
});

/// Profil = identitas dari sesi auth + foto lokal. Provider ikut berubah saat
/// login/logout karena membaca [authControllerProvider].
class UserNotifier extends StateNotifier<AsyncValue<User?>> {
  UserNotifier(this._repository, User? initial)
      : super(AsyncValue.data(initial)) {
    if (initial != null) _muatFoto(initial);
  }

  final UserRepository _repository;

  Future<void> _muatFoto(User user) async {
    final foto = await _repository.getProfilePhoto();
    if (!mounted || foto == null) return;
    final sekarang = state.value;
    if (sekarang == null) return;
    state = AsyncValue.data(
      User(
        nama: sekarang.nama,
        email: sekarang.email,
        avatarBase64: foto,
      ),
    );
  }

  Future<Failure?> updateProfilePhoto(String? avatarBase64) async {
    final failure = await _repository.updateProfilePhoto(avatarBase64);
    if (failure != null) return failure;

    final user = state.value;
    if (user != null) {
      state = AsyncValue.data(
        User(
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
  final auth = ref.watch(authControllerProvider);
  return UserNotifier(ref.watch(userRepositoryProvider), auth.user);
});

/// Preferensi prioritas lokasi GPS untuk form prediksi, disimpan lokal.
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
  return GpsPriorityNotifier();
});

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failures.dart';
import '../../../user/domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';

enum AuthStatus { memuat, keluar, masuk }

/// Status sesi yang dipakai router. Token tidak pernah masuk ke state UI.
class AuthState {
  const AuthState({required this.status, this.user});

  const AuthState.memuat() : this(status: AuthStatus.memuat);
  const AuthState.keluar() : this(status: AuthStatus.keluar);
  const AuthState.masuk(User user) : this(status: AuthStatus.masuk, user: user);

  final AuthStatus status;
  final User? user;

  bool get sudahMasuk => status == AuthStatus.masuk && user != null;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repository) : super(const AuthState.memuat()) {
    _pulihkanSesi();
  }

  final AuthRepository _repository;

  Future<void> _pulihkanSesi() async {
    final hasil = await _repository.restore();
    if (!mounted) return;
    state = hasil.session == null
        ? const AuthState.keluar()
        : AuthState.masuk(hasil.session!.user);
  }

  Future<Failure?> masuk({
    required String email,
    required String password,
  }) async {
    final hasil = await _repository.login(email: email, password: password);
    if (!mounted) return hasil.failure;
    if (hasil.session == null) return hasil.failure;
    state = AuthState.masuk(hasil.session!.user);
    return null;
  }

  Future<({Failure? failure, String? emailVerifikasi})> daftar({
    required String username,
    required String email,
    required String password,
  }) async {
    final hasil = await _repository.register(
      username: username,
      email: email,
      password: password,
    );
    if (!mounted) {
      return (failure: hasil.failure, emailVerifikasi: null);
    }
    if (hasil.session != null) {
      state = AuthState.masuk(hasil.session!.user);
    }
    return (
      failure: hasil.failure,
      emailVerifikasi: hasil.emailVerifikasi,
    );
  }

  Future<Failure?> verifikasiEmail({
    required String email,
    required String code,
  }) async {
    final hasil = await _repository.verifyEmail(email: email, code: code);
    if (!mounted) return hasil.failure;
    if (hasil.session != null) {
      state = AuthState.masuk(hasil.session!.user);
      return null;
    }
    return hasil.failure;
  }

  Future<Failure?> kirimUlangKode({
    required String email,
    String purpose = 'daftar',
  }) {
    return _repository.resendCode(email: email, purpose: purpose);
  }

  Future<Failure?> mintaResetSandi({required String email}) {
    return _repository.requestPasswordReset(email: email);
  }

  Future<Failure?> resetSandi({
    required String email,
    required String code,
    required String newPassword,
  }) {
    return _repository.resetPassword(
      email: email,
      code: code,
      newPassword: newPassword,
    );
  }

  /// Ganti sandi akun aktif. Berhasil berarti semua sesi dicabut server,
  /// termasuk sesi di perangkat ini.
  Future<Failure?> gantiSandi({
    required String oldPassword,
    required String newPassword,
  }) async {
    final failure = await _repository.changePassword(
      oldPassword: oldPassword,
      newPassword: newPassword,
    );
    if (!mounted) return failure;
    if (failure == null) state = const AuthState.keluar();
    return failure;
  }

  Future<Failure?> masukGoogle() async {
    final hasil = await _repository.loginWithGoogle();
    if (!mounted) return hasil.failure;
    if (hasil.session != null) {
      state = AuthState.masuk(hasil.session!.user);
      return null;
    }
    return hasil.failure;
  }

  Future<void> keluar() async {
    // Kegagalan logout lokal tidak perlu menahan user: router sudah
    // mengarahkan ke halaman publik, dan token refresh sudah dicoba dicabut.
    await _repository.logout();
    if (!mounted) return;
    state = const AuthState.keluar();
  }
}

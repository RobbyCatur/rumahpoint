import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/failures.dart';
import '../../../user/domain/entities/user.dart';
import '../../domain/repositories/auth_repository.dart';

enum AuthStatus { memuat, keluar, masuk }

/// Status sesi yang dipakai router. Token tidak pernah masuk ke state UI.
class AuthState {
  const AuthState({required this.status, this.user, this.keLogin = false});

  const AuthState.memuat() : this(status: AuthStatus.memuat);
  const AuthState.keluar({bool keLogin = false})
      : this(status: AuthStatus.keluar, keLogin: keLogin);
  const AuthState.masuk(User user) : this(status: AuthStatus.masuk, user: user);

  final AuthStatus status;
  final User? user;
  final bool keLogin;

  bool get sudahMasuk => status == AuthStatus.masuk && user != null;
}

class AuthController extends StateNotifier<AuthState> {
  AuthController(this._repository) : super(const AuthState.memuat()) {
    _pulihkanSesi();
  }

  final AuthRepository _repository;
  int _epoch = 0;

  Future<void> _pulihkanSesi() async {
    final epoch = ++_epoch;
    final hasil = await _repository.restore();
    if (!mounted || epoch != _epoch) return;
    state = hasil.session == null
        ? const AuthState.keluar()
        : AuthState.masuk(hasil.session!.user);
  }

  Future<Failure?> masuk({
    required String email,
    required String password,
  }) async {
    final epoch = ++_epoch;
    final hasil = await _repository.login(email: email, password: password);
    if (!mounted || epoch != _epoch) return hasil.failure;
    if (hasil.session == null) return hasil.failure;
    state = AuthState.masuk(hasil.session!.user);
    return null;
  }

  Future<({Failure? failure, String? emailVerifikasi})> daftar({
    required String username,
    required String email,
    required String password,
  }) async {
    final epoch = ++_epoch;
    final hasil = await _repository.register(
      username: username,
      email: email,
      password: password,
    );
    if (!mounted || epoch != _epoch) {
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
    final epoch = ++_epoch;
    final hasil = await _repository.verifyEmail(email: email, code: code);
    if (!mounted || epoch != _epoch) return hasil.failure;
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
  /// namun state lokal baru dikosongkan lewat [selesaikanGantiSandi] setelah
  /// dialog konfirmasi dibaca pengguna.
  Future<Failure?> gantiSandi({
    required String oldPassword,
    required String newPassword,
  }) async {
    final epoch = ++_epoch;
    final failure = await _repository.changePassword(
      oldPassword: oldPassword, newPassword: newPassword);
    if (mounted && epoch == _epoch && failure?.code == 'session_expired') {
      state = const AuthState.keluar(keLogin: true);
    }
    return failure;
  }

  /// Bersihkan sesi aktif setelah pengguna mengonfirmasi ganti sandi agar
  /// router mengarahkan langsung ke layar login.
  void selesaikanGantiSandi() {
    if (!mounted) return;
    state = const AuthState.keluar(keLogin: true);
  }

  /// Ubah username akun aktif tanpa memutus sesi maupun berpindah layar.
  Future<Failure?> ubahNama(String username) async {
    final epoch = ++_epoch;
    final hasil = await _repository.updateUsername(username: username);
    if (!mounted || epoch != _epoch) return hasil.failure;
    if (hasil.session != null) {
      state = AuthState.masuk(hasil.session!.user);
      return null;
    }
    if (hasil.failure?.code == 'session_expired') {
      state = const AuthState.keluar(keLogin: true);
    }
    return hasil.failure;
  }

  Future<Failure?> masukGoogle() async {
    final epoch = ++_epoch;
    final hasil = await _repository.loginWithGoogle();
    if (!mounted || epoch != _epoch) return hasil.failure;
    if (hasil.session != null) {
      state = AuthState.masuk(hasil.session!.user);
      return null;
    }
    return hasil.failure;
  }

  void sesiBerakhir() {
    _epoch++;
    if (mounted) state = const AuthState.keluar(keLogin: true);
  }

  Future<void> keluar() async {
    // Kegagalan logout lokal tidak perlu menahan user: router sudah
    // mengarahkan ke halaman publik, dan token refresh sudah dicoba dicabut.
    _epoch++;
    if (mounted) state = const AuthState.keluar();
    await _repository.logout();
  }
}

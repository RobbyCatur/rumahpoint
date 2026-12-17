import '../../../../core/failures.dart';
import '../entities/auth_session.dart';

/// Kontrak sesi login. Implementasi menyimpan token di secure storage dan
/// memanggil `/auth/*`; presentation tidak pernah menyentuh token mentah.
abstract class AuthRepository {
  Future<({AuthSession? session, Failure? failure})> login({
    required String email,
    required String password,
  });

  /// Respons bisa berupa sesi langsung (akun lama) atau tantangan verifikasi
  /// email. `emailVerifikasi` diisi bila backend meminta kode dikonfirmasi.
  Future<({
    AuthSession? session,
    String? emailVerifikasi,
    Failure? failure,
  })> register({
    required String username,
    required String email,
    required String password,
  });

  Future<({AuthSession? session, Failure? failure})> verifyEmail({
    required String email,
    required String code,
  });

  Future<Failure?> resendCode({
    required String email,
    required String purpose,
  });

  Future<Failure?> requestPasswordReset({required String email});

  Future<Failure?> resetPassword({
    required String email,
    required String code,
    required String newPassword,
  });

  /// Ganti sandi akun yang sedang masuk. Server mencabut semua sesi setelah
  /// berhasil, jadi implementasi juga menghapus sesi lokal.
  Future<Failure?> changePassword({
    required String oldPassword,
    required String newPassword,
  });

  /// Ubah username akun yang sedang masuk dan perbarui sesi lokal tanpa
  /// mencabut refresh token maupun sesi perangkat lain.
  Future<({AuthSession? session, Failure? failure})> updateUsername({
    required String username,
  });

  /// Buka sesi lewat Google Sign-In. `null` failure + `null` session berarti
  /// pengguna membatalkan dialog Google.
  Future<({AuthSession? session, Failure? failure})> loginWithGoogle();

  /// Pulihkan sesi saat aplikasi dibuka. Rotasi refresh token dilakukan bila
  /// server bisa dihubungi; saat offline sesi lokal dipertahankan.
  Future<({AuthSession? session, Failure? failure})> restore();

  /// Revoke refresh token (best effort) lalu hapus sesi lokal.
  Future<Failure?> logout();
}

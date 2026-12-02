import '../../../../core/failures.dart';
import '../entities/auth_session.dart';

/// Kontrak sesi login. Implementasi menyimpan token di secure storage dan
/// memanggil `/auth/*`; presentation tidak pernah menyentuh token mentah.
abstract class AuthRepository {
  Future<({AuthSession? session, Failure? failure})> login({
    required String email,
    required String password,
  });

  Future<({AuthSession? session, Failure? failure})> register({
    required String username,
    required String email,
    required String password,
  });

  /// Pulihkan sesi saat aplikasi dibuka. Rotasi refresh token dilakukan bila
  /// server bisa dihubungi; saat offline sesi lokal dipertahankan.
  Future<({AuthSession? session, Failure? failure})> restore();

  /// Revoke refresh token (best effort) lalu hapus sesi lokal.
  Future<Failure?> logout();
}

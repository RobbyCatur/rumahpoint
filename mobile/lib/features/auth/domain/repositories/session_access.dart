import '../entities/auth_session.dart';

/// Akses sesi untuk request ber-token; implementasi menyatukan rotasi paralel.
abstract class SessionAccess {
  Future<AuthSession?> sessionForRequest({bool forceRefresh = false});

  /// Cabut sesi; [expectedAccessToken] menjaga request usang dari akun lain
  /// tidak mencabut sesi baru yang sudah terpasang.
  Future<void> invalidateSession({String? expectedAccessToken});
}

class SessionExpired implements Exception {
  const SessionExpired();
}

class NullSessionAccess implements SessionAccess {
  const NullSessionAccess();

  @override
  Future<AuthSession?> sessionForRequest({bool forceRefresh = false}) async => null;

  @override
  Future<void> invalidateSession({String? expectedAccessToken}) async {}
}

String sessionOwner(AuthSession session) => session.user.id == null
    ? 'email:${session.user.email.trim().toLowerCase()}'
    : 'id:${session.user.id}';

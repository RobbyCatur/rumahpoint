import '../../../user/domain/entities/user.dart';

/// Sesi login hasil `/auth/login`, `/auth/register`, atau `/auth/refresh`.
///
/// Entity murni: tidak tahu Dio, JSON, maupun secure storage. Token tidak
/// pernah ditampilkan ke UI; controller hanya memakai `user`.
class AuthSession {
  const AuthSession({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
    required this.familyId,
    required this.accessExpiresAt,
  });

  final User user;
  final String accessToken;
  final String refreshToken;
  final String familyId;
  final DateTime accessExpiresAt;
}

import '../../../user/data/models/user_model.dart';
import '../../../user/domain/entities/user.dart';
import '../../domain/entities/auth_session.dart';

/// Mapping JSON backend / penyimpanan lokal ke [AuthSession].
class AuthSessionModel extends AuthSession {
  const AuthSessionModel({
    required super.user,
    required super.accessToken,
    required super.refreshToken,
    required super.familyId,
    required super.accessExpiresAt,
  });

  /// Respons `/auth/login|register|refresh`. `expires_in` adalah detik sisa
  /// access token (RFC 6749), bukan waktu absolut.
  factory AuthSessionModel.fromApiJson(Map<String, dynamic> json) {
    final access = json['access_token']?.toString() ?? '';
    final refresh = json['refresh_token']?.toString() ?? '';
    if (access.isEmpty || refresh.isEmpty) {
      throw const FormatException('Respons sesi tidak lengkap');
    }

    final userJson = json['user'];
    final user = userJson is Map
        ? UserModel.fromAuthJson(Map<String, dynamic>.from(userJson))
        : const UserModel(nama: '', email: '');

    final detik = (json['expires_in'] as num?)?.toInt() ?? 15 * 60;
    return AuthSessionModel(
      user: user,
      accessToken: access,
      refreshToken: refresh,
      familyId: json['family_id']?.toString() ?? '',
      accessExpiresAt: DateTime.now().toUtc().add(Duration(seconds: detik)),
    );
  }

  factory AuthSessionModel.fromStorageJson(Map<String, dynamic> json) {
    final userJson = json['user'];
    return AuthSessionModel(
      user: userJson is Map
          ? UserModel.fromJson(Map<String, dynamic>.from(userJson))
          : const UserModel(nama: '', email: ''),
      accessToken: json['access_token']?.toString() ?? '',
      refreshToken: json['refresh_token']?.toString() ?? '',
      familyId: json['family_id']?.toString() ?? '',
      accessExpiresAt:
          DateTime.tryParse(json['access_expires_at']?.toString() ?? '') ??
          DateTime.fromMillisecondsSinceEpoch(0, isUtc: true),
    );
  }

  Map<String, dynamic> toStorageJson() => {
    'user': UserModel(id: user.id, nama: user.nama, email: user.email).toJson(),
    'access_token': accessToken,
    'refresh_token': refreshToken,
    'family_id': familyId,
    'access_expires_at': accessExpiresAt.toUtc().toIso8601String(),
  };

  @override
  AuthSessionModel copyWith({
    User? user,
    String? accessToken,
    String? refreshToken,
    String? familyId,
    DateTime? accessExpiresAt,
  }) {
    return AuthSessionModel(
      user: user ?? this.user,
      accessToken: accessToken ?? this.accessToken,
      refreshToken: refreshToken ?? this.refreshToken,
      familyId: familyId ?? this.familyId,
      accessExpiresAt: accessExpiresAt ?? this.accessExpiresAt,
    );
  }

  /// Gabungkan respons `PATCH /auth/profile` ke sesi aktif sambil
  /// mempertahankan `refreshToken` dan `familyId`.
  AuthSessionModel withUpdatedProfile(Map<String, dynamic> json) {
    final userJson = json['user'];
    if (userJson is! Map) {
      throw const FormatException('Respons profil tidak lengkap');
    }
    final parsedUser = UserModel.fromAuthJson(
      Map<String, dynamic>.from(userJson),
    );
    final nextUser = UserModel(
      id: parsedUser.id ?? user.id,
      nama: parsedUser.nama.isNotEmpty ? parsedUser.nama : user.nama,
      email: parsedUser.email.isNotEmpty ? parsedUser.email : user.email,
    );
    final rawAccess = json['access_token']?.toString().trim() ?? '';
    final nextAccess = rawAccess.isNotEmpty ? rawAccess : accessToken;
    return copyWith(
      user: nextUser,
      accessToken: nextAccess,
      accessExpiresAt: _parseExpiry(json, accessExpiresAt),
    );
  }

  static DateTime _parseExpiry(Map<String, dynamic> json, DateTime fallback) {
    final expiresIn = json['expires_in'];
    if (expiresIn is num) {
      return DateTime.now().toUtc().add(Duration(seconds: expiresIn.toInt()));
    }
    final raw = json['access_kedaluarsa']?.toString().trim() ?? '';
    if (raw.isNotEmpty) {
      final normalized = raw.contains('T') ? raw : raw.replaceFirst(' ', 'T');
      final hasTz =
          normalized.endsWith('Z') ||
          RegExp(r'[+-]\d{2}:?\d{2}$').hasMatch(normalized);
      final parsed = DateTime.tryParse(hasTz ? normalized : '${normalized}Z');
      if (parsed != null) return parsed.toUtc();
    }
    return fallback;
  }
}

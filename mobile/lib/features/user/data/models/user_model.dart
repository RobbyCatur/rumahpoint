import '../../domain/entities/user.dart';

/// Representasi data pengguna (JSON backend / penyimpanan sesi) + mapping
/// ke entity.
class UserModel extends User {
  const UserModel({
    required super.nama,
    required super.email,
    super.avatarBase64,
    super.id,
  });

  factory UserModel.fromJson(Map<String, dynamic> j) => UserModel(
    id: j['id']?.toString(),
    nama: (j['nama'] ?? j['username'] ?? '').toString(),
    email: (j['email'] ?? '').toString(),
    avatarBase64: j['avatarBase64']?.toString(),
  );

  /// Profil dari `/auth/*` memakai `username` sebagai nama tampilan.
  factory UserModel.fromAuthJson(Map<String, dynamic> j) => UserModel(
    id: j['id']?.toString(),
    nama: (j['username'] ?? j['nama'] ?? '').toString(),
    email: (j['email'] ?? '').toString(),
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'nama': nama,
    'email': email,
    'avatarBase64': avatarBase64,
  };
}

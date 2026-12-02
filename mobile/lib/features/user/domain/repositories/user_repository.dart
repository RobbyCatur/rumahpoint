import '../../../../core/failures.dart';

/// Kontrak data profil lokal. Identitas dan sesi login dikelola fitur auth;
/// repository ini hanya menyimpan foto profil di perangkat.
abstract class UserRepository {
  /// Foto profil terakhir (base64), atau null bila belum pernah diubah.
  Future<String?> getProfilePhoto();

  /// Simpan/hapus foto profil dan kembalikan error bila penyimpanan gagal.
  Future<Failure?> updateProfilePhoto(String? avatarBase64);
}

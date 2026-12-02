import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/failures.dart';
import '../../../../core/storage_keys.dart';
import '../../domain/repositories/user_repository.dart';

/// Foto profil disimpan lokal; identitas user berasal dari AuthController.
class UserRepositoryImpl implements UserRepository {
  const UserRepositoryImpl();

  @override
  Future<String?> getProfilePhoto() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(StorageKeys.profilePhoto);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Failure?> updateProfilePhoto(String? avatarBase64) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (avatarBase64 == null) {
        await prefs.remove(StorageKeys.profilePhoto);
      } else {
        await prefs.setString(StorageKeys.profilePhoto, avatarBase64);
      }
      return null;
    } catch (e) {
      return LocalFailure('Gagal menyimpan foto profil: $e');
    }
  }
}

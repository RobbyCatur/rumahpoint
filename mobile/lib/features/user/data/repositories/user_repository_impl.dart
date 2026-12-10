import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/account_sync.dart';
import '../../../../core/account_storage_lock.dart';
import '../../../../core/storage_keys.dart';

import '../../../../core/failures.dart';
import '../../domain/repositories/user_repository.dart';

/// Foto profil disimpan lokal; identitas user berasal dari AuthController.
class UserRepositoryImpl implements UserRepository {
  const UserRepositoryImpl({this.accountScope, this.sync});

  final String? accountScope;
  final AccountSyncPort? sync;
  String? get _key => accountStorageKey(StorageKeys.profilePhoto, accountScope);

  @override
  Future<String?> getProfilePhoto() async {
    final key = _key;
    if (key == null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(key);
    } catch (_) {
      return null;
    }
  }

  @override
  Future<Failure?> updateProfilePhoto(String? avatarBase64) async {
    final key = _key;
    if (key == null) return null;
    try {
      await AccountStorageLock.run(accountScope, () async {
        final prefs = await SharedPreferences.getInstance();
        if (avatarBase64 == null) {
          await prefs.remove(key);
        } else {
          await prefs.setString(key, avatarBase64);
        }
      });
      final sync = this.sync;
      if (sync != null) {
        if (avatarBase64 == null) {
          await sync.enqueueProfileDelete('photo');
        } else {
          await sync.enqueueProfile('photo', avatarBase64);
        }
      }
      return null;
    } catch (e) {
      return LocalFailure('Gagal menyimpan foto profil: $e');
    }
  }
}

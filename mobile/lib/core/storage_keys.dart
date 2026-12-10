/// Kunci penyimpanan lokal yang dipakai lintas fitur.
///
/// Token hanya boleh hidup di `flutter_secure_storage`; foto profil tetap di
/// `shared_preferences` karena bukan kredensial.
abstract final class StorageKeys {
  static const authSession = 'rp_auth_session';
  static const profilePhoto = 'rp_profile_photo';
  static const gpsPriority = 'rp_gps_priority';
}

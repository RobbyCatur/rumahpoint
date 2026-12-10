import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/account_sync.dart';
import '../../../../core/account_storage_lock.dart';
import '../../../../core/storage_keys.dart';

import '../../domain/repositories/wilayah_preference_repository.dart';

/// Preferensi wilayah disimpan di SharedPreferences (perangkat ini saja),
/// sehingga tetap ada setelah aplikasi ditutup.
class WilayahPreferenceRepositoryImpl implements WilayahPreferenceRepository {
  WilayahPreferenceRepositoryImpl({this.accountScope, this.sync});
  final String? accountScope;
  final AccountSyncPort? sync;
  String? get _key => accountStorageKey('rp_preferensi_wilayah', accountScope);

  @override
  Future<({String nama, String provinsi})?> baca() async {
    final key = _key;
    if (key == null) return null;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(key);
    if (raw == null) return null;
    try {
      final map = Map<String, dynamic>.from(jsonDecode(raw) as Map);
      final nama = map['nama'];
      final provinsi = map['provinsi'];
      if (nama is! String || provinsi is! String) return null;
      if (nama.isEmpty || provinsi.isEmpty) return null;
      return (nama: nama, provinsi: provinsi);
    } catch (_) {
      return null; // data korup → anggap belum pernah disimpan
    }
  }

  @override
  Future<void> simpan({required String nama, required String provinsi}) async {
    final key = _key;
    if (key == null) return;
    await AccountStorageLock.run(accountScope, () async {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        key,
        jsonEncode({'nama': nama, 'provinsi': provinsi}),
      );
    });
    final sync = this.sync;
    if (sync != null) {
      await sync.enqueueProfile('region', {
        'nama': nama,
        'provinsi': provinsi,
      });
    }
  }
}

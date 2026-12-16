import 'package:flutter/painting.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../features/prediction/data/services/wilayah_service.dart';
import '../features/prediction/presentation/providers/prediction_providers.dart';
import 'account_scope.dart';
import 'account_storage_lock.dart';
import 'storage_keys.dart';

/// Pembersih cache aman: hanya menghapus cache memori (gambar, JSON wilayah)
/// serta draf formulir lokal & key legacy, tanpa menyentuh sesi, riwayat,
/// antrean sinkronisasi, pengaturan aktif, maupun data akun lain.
class AppCacheService {
  const AppCacheService({this.accountScope, this.onInvalidateWilayah});

  final String? accountScope;
  final VoidCallback? onInvalidateWilayah;

  static const _draftPrefix = 'rp_draft';

  static const legacyKeys = <String>[
    'rp_history',
    'rp_draft',
    'rp_profile_photo',
    'rp_preferensi_wilayah',
    'rp_theme_mode',
    'rp_tutorial_v1_beranda',
    'rp_tutorial_v1_riwayat',
    'rp_tutorial_v1_profil',
  ];

  /// Bersihkan cache gambar memori, cache wilayah, draf lokal akun aktif,
  /// dan key legacy dari [SharedPreferences].
  Future<void> clearCache() async {
    PaintingBinding.instance.imageCache.clear();
    PaintingBinding.instance.imageCache.clearLiveImages();
    WilayahService.clearCache();
    onInvalidateWilayah?.call();

    await AccountStorageLock.run(accountScope, () async {
      final prefs = await SharedPreferences.getInstance();
      final draftKey = accountStorageKey(_draftPrefix, accountScope);
      if (draftKey != null) {
        await prefs.remove(draftKey);
      }
      for (final key in legacyKeys) {
        await prefs.remove(key);
      }
    });
  }
}

final appCacheServiceProvider = Provider<AppCacheService>((ref) {
  final scope = ref.watch(accountScopeProvider);
  return AppCacheService(
    accountScope: scope,
    onInvalidateWilayah: () {
      ref.invalidate(wilayahProvider);
      ref.invalidate(batasWilayahProvider);
    },
  );
});

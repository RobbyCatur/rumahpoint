import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/core/account_scope.dart';
import 'package:rumahpoint/core/app_cache_service.dart';
import 'package:rumahpoint/features/prediction/data/services/wilayah_service.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/user/presentation/screens/settings_screen.dart';
import 'package:rumahpoint/theme.dart';

Map<String, Object> _seedPrefs() => <String, Object>{
  // Target hapus: draf akun aktif & key legacy tanpa suffix.
  'rp_draft_account_id:1': '{"lt":120}',
  'rp_history': ['legacy-history'],
  'rp_draft': '{"lt":90}',
  'rp_profile_photo': 'legacy-photo',
  'rp_preferensi_wilayah': '{"nama":"Bekasi","provinsi":"Jawa Barat"}',
  'rp_theme_mode': true,
  'rp_tutorial_v1_beranda': true,
  'rp_tutorial_v1_riwayat': true,
  'rp_tutorial_v1_profil': true,
  // Data yang wajib tetap utuh untuk akun aktif.
  'rp_history_account_id:1': ['history-1'],
  'rp_sync_ops_account_id:1': ['op-1'],
  'rp_sync_cursor_account_id:1': 42,
  'rp_profile_photo_account_id:1': 'photo-1',
  'rp_preferensi_wilayah_account_id:1': '{"nama":"Malang","provinsi":"Jawa Timur"}',
  'rp_theme_mode_v2': 'dark',
  'rp_gps_priority': true,
  'rp_tutorial_v2_beranda': true,
  'rp_tutorial_v2_riwayat': true,
  'rp_tutorial_v2_profil': true,
  // Data milik akun lain juga wajib tetap utuh.
  'rp_draft_account_id:2': '{"lt":200}',
  'rp_history_account_id:2': ['history-2'],
};

Future<ui.Image> _dummyImage() async {
  final recorder = ui.PictureRecorder();
  Canvas(recorder).drawRect(
    const Rect.fromLTWH(0, 0, 4, 4),
    Paint()..color = const Color(0xFFFFFFFF),
  );
  final picture = recorder.endRecording();
  final image = await picture.toImage(4, 4);
  picture.dispose();
  return image;
}

class _StaticImageKey {
  const _StaticImageKey();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets(
    'AppCacheService.clearCache menghapus draf aktif, legacy keys, serta cache memori dan menjaga data penting',
    (tester) async {
      SharedPreferences.setMockInitialValues(_seedPrefs());
      WilayahService.clearCache();

      final container = ProviderContainer(
        overrides: [accountScopeProvider.overrideWithValue('id:1')],
      );
      addTearDown(container.dispose);

      // Muat cache wilayah & batas ke memori dan provider, serta isi imageCache.
      final wilayahSebelum = await tester.runAsync(
        () => container.read(wilayahProvider.future),
      );
      final batasSebelum = await tester.runAsync(
        () => container.read(batasWilayahProvider.future),
      );
      expect(
        identical(await tester.runAsync(WilayahService.load), wilayahSebelum),
        isTrue,
      );
      expect(
        identical(await tester.runAsync(WilayahService.loadBatas), batasSebelum),
        isTrue,
      );

      final image = (await tester.runAsync(_dummyImage))!;
      PaintingBinding.instance.imageCache.putIfAbsent(
        const _StaticImageKey(),
        () => OneFrameImageStreamCompleter(
          Future<ImageInfo>.value(ImageInfo(image: image)),
        ),
      );
      await tester.pump();
      expect(PaintingBinding.instance.imageCache.currentSize, greaterThan(0));

      await container.read(appCacheServiceProvider).clearCache();
      await tester.pump(const Duration(milliseconds: 1));

      // Cache memori gambar, wilayah, dan provider harus bersih/di-invalidate.
      expect(PaintingBinding.instance.imageCache.currentSize, 0);
      expect(PaintingBinding.instance.imageCache.liveImageCount, 0);
      final wilayahSetelah = await tester.runAsync(
        () => container.read(wilayahProvider.future),
      );
      final batasSetelah = await tester.runAsync(
        () => container.read(batasWilayahProvider.future),
      );
      expect(identical(wilayahSetelah, wilayahSebelum), isFalse);
      expect(identical(batasSetelah, batasSebelum), isFalse);
      await tester.pump(const Duration(milliseconds: 1));

      final prefs = await SharedPreferences.getInstance();
      // Key yang harus terhapus.
      expect(prefs.containsKey('rp_draft_account_id:1'), isFalse);
      for (final legacy in const [
        'rp_history',
        'rp_draft',
        'rp_profile_photo',
        'rp_preferensi_wilayah',
        'rp_theme_mode',
        'rp_tutorial_v1_beranda',
        'rp_tutorial_v1_riwayat',
        'rp_tutorial_v1_profil',
      ]) {
        expect(prefs.containsKey(legacy), isFalse, reason: legacy);
      }

      // Key yang wajib tetap utuh.
      expect(prefs.getStringList('rp_history_account_id:1'), ['history-1']);
      expect(prefs.getStringList('rp_sync_ops_account_id:1'), ['op-1']);
      expect(prefs.getInt('rp_sync_cursor_account_id:1'), 42);
      expect(prefs.getString('rp_profile_photo_account_id:1'), 'photo-1');
      expect(
        prefs.getString('rp_preferensi_wilayah_account_id:1'),
        '{"nama":"Malang","provinsi":"Jawa Timur"}',
      );
      expect(prefs.getString('rp_theme_mode_v2'), 'dark');
      expect(prefs.getBool('rp_gps_priority'), isTrue);
      expect(prefs.getBool('rp_tutorial_v2_beranda'), isTrue);
      expect(prefs.getBool('rp_tutorial_v2_riwayat'), isTrue);
      expect(prefs.getBool('rp_tutorial_v2_profil'), isTrue);
      expect(prefs.getString('rp_draft_account_id:2'), '{"lt":200}');
      expect(prefs.getStringList('rp_history_account_id:2'), ['history-2']);
    },
  );

  testWidgets(
    'SettingsScreen Hapus cache: Batal mempertahankan data, Hapus membersihkan cache & menampilkan snackbar',
    (tester) async {
      SharedPreferences.setMockInitialValues(_seedPrefs());

      await tester.pumpWidget(
        ProviderScope(
          overrides: [accountScopeProvider.overrideWithValue('id:1')],
          child: MaterialApp(
            theme: buildAppTheme(),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(find.text('Hapus cache'), 200);
      expect(find.text('Penyimpanan'), findsOneWidget);
      expect(find.text('Hapus cache'), findsOneWidget);
      expect(
        find.text('Bersihkan data sementara dan isian formulir belum dihitung'),
        findsOneWidget,
      );

      // 1. Ketuk Hapus cache lalu Batal -> tidak ada yang terhapus.
      await tester.tap(find.text('Hapus cache'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus cache?'), findsOneWidget);
      expect(
        find.text(
          'Data sementara gambar, wilayah, dan isian formulir yang belum '
          'dihitung akan dibersihkan. Sesi masuk, riwayat, dan pengaturan akun '
          'tetap aman.',
        ),
        findsOneWidget,
      );

      await tester.tap(find.text('Batal'));
      await tester.pumpAndSettle();
      expect(find.text('Hapus cache?'), findsNothing);
      expect(find.text('Cache berhasil dihapus.'), findsNothing);

      final prefsAfterCancel = await SharedPreferences.getInstance();
      expect(prefsAfterCancel.containsKey('rp_draft_account_id:1'), isTrue);
      expect(prefsAfterCancel.containsKey('rp_draft'), isTrue);
      expect(prefsAfterCancel.containsKey('rp_history'), isTrue);
      expect(prefsAfterCancel.containsKey('rp_tutorial_v1_beranda'), isTrue);
      expect(prefsAfterCancel.containsKey('rp_tutorial_v1_riwayat'), isTrue);
      expect(prefsAfterCancel.containsKey('rp_tutorial_v1_profil'), isTrue);

      // 2. Ketuk Hapus cache lalu Hapus -> cache bersih & snackbar tampil.
      await tester.tap(find.text('Hapus cache'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hapus'));
      await tester.pumpAndSettle();

      expect(find.text('Cache berhasil dihapus.'), findsOneWidget);

      final prefsAfterConfirm = await SharedPreferences.getInstance();
      expect(prefsAfterConfirm.containsKey('rp_draft_account_id:1'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_draft'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_history'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_profile_photo'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_preferensi_wilayah'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_theme_mode'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_tutorial_v1_beranda'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_tutorial_v1_riwayat'), isFalse);
      expect(prefsAfterConfirm.containsKey('rp_tutorial_v1_profil'), isFalse);

      expect(prefsAfterConfirm.getBool('rp_gps_priority'), isTrue);
      expect(prefsAfterConfirm.getBool('rp_tutorial_v2_beranda'), isTrue);
      expect(prefsAfterConfirm.getBool('rp_tutorial_v2_riwayat'), isTrue);
      expect(prefsAfterConfirm.getBool('rp_tutorial_v2_profil'), isTrue);
      expect(
        prefsAfterConfirm.getStringList('rp_history_account_id:1'),
        ['history-1'],
      );
      expect(
        prefsAfterConfirm.getString('rp_draft_account_id:2'),
        '{"lt":200}',
      );
    },
  );
}

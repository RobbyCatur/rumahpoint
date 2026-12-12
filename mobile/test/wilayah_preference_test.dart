import 'package:rumahpoint/core/account_scope.dart';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/features/prediction/data/services/location_service.dart';
import 'package:rumahpoint/features/prediction/data/services/wilayah_service.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/user/presentation/providers/user_providers.dart';
import 'package:rumahpoint/screens/prediction_form_screen.dart';

/// GPS palsu: titik pusat Kota Malang.
class _GpsMalang extends LocationService {
  @override
  Future<({double lat, double lng})?> currentPosition() async =>
      (lat: -7.9666, lng: 112.6326);
}

/// Preferensi wilayah: disimpan lewat [WilayahPreferenceController], dipakai
/// sebagai nilai awal form prediksi.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'Simpan preferensi wilayah → tertulis ke penyimpanan dan Beranda memakainya',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      useTallSurface(tester);

      final container = ProviderContainer(
        overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
          gpsPriorityProvider.overrideWith(
            (ref) => GpsPriorityNotifier(initial: false),
          ),
        ],
      );
      addTearDown(container.dispose);

      final malang = WilayahService.cari(
        await container.read(wilayahProvider.future),
        'Malang',
        'Jawa Timur',
      );
      expect(malang, isNotNull);
      await container.read(wilayahPreferenceProvider.notifier).simpan(malang!);

      final prefs = await SharedPreferences.getInstance();
      final tersimpan =
          jsonDecode(prefs.getString('rp_preferensi_wilayah_account_id:uji')!)
              as Map<String, dynamic>;
      expect(tersimpan['nama'], 'Malang');
      expect(tersimpan['provinsi'], 'Jawa Timur');

      // Sesi baru (aplikasi ditutup lalu dibuka lagi): tree dan container
      // dibangun ulang, dan form Beranda memakai preferensi dari penyimpanan
      // — bukan deteksi GPS, bukan draft angka.
      final containerBaru = ProviderContainer(
        overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
          gpsPriorityProvider.overrideWith(
            (ref) => GpsPriorityNotifier(initial: false),
          ),
        ],
      );
      addTearDown(containerBaru.dispose);
      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: containerBaru,
          child: const MaterialApp(home: PredictionFormScreen()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Malang, Jawa Timur'), findsOneWidget);
    },
  );

  testWidgets('Beranda mengikuti perubahan preferensi & kembali ke preferensi '
      'setelah dibuka ulang meski pernah diubah manual', (tester) async {
    SharedPreferences.setMockInitialValues({
      'rp_preferensi_wilayah_account_id:uji': jsonEncode({
        'nama': 'Malang',
        'provinsi': 'Jawa Timur',
      }),
    });
    useTallSurface(tester);

    final container = ProviderContainer(
      overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
        gpsPriorityProvider.overrideWith(
          (ref) => GpsPriorityNotifier(initial: false),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PredictionFormScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Malang, Jawa Timur'), findsOneWidget);

    // Ubah preferensi wilayah → form prediksi yang sedang terbuka langsung ikut.
    final surabaya = WilayahService.cari(
      await container.read(wilayahProvider.future),
      'Surabaya',
      'Jawa Timur',
    );
    expect(surabaya, isNotNull);
    await container.read(wilayahPreferenceProvider.notifier).simpan(surabaya!);
    await tester.pumpAndSettle();
    expect(find.text('Surabaya, Jawa Timur'), findsOneWidget);

    // Ubah manual di Beranda: hanya berlaku selama sesi ini.
    await tester.tap(find.text('Surabaya, Jawa Timur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jawa Barat').first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Bekasi'));
    await tester.pumpAndSettle();
    expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);

    // Sesi baru → kembali ke preferensi tersimpan (Surabaya), bukan Bekasi.
    final containerBaru = ProviderContainer(
      overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
        gpsPriorityProvider.overrideWith(
          (ref) => GpsPriorityNotifier(initial: false),
        ),
      ],
    );
    addTearDown(containerBaru.dispose);
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: containerBaru,
        child: const MaterialApp(home: PredictionFormScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Surabaya, Jawa Timur'), findsOneWidget);
  });

  testWidgets('Preferensi tersimpan tapi namanya tidak dikenal lagi → '
      'Beranda tidak memaksa dan tetap memberi ruang deteksi GPS', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'rp_preferensi_wilayah_account_id:uji': jsonEncode({
        'nama': 'Kota Unknown',
        'provinsi': 'Provinsi Unknown',
      }),
    });
    useTallSurface(tester);

    final container = ProviderContainer(
      overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
        gpsPriorityProvider.overrideWith(
          (ref) => GpsPriorityNotifier(initial: false),
        ),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PredictionFormScreen()),
      ),
    );
    await tester.pumpAndSettle();

    expect(container.read(wilayahPreferenceProvider), isNull);
    expect(find.text('Pilih kabupaten/kota'), findsOneWidget);
  });

  testWidgets('Sakelar prioritas GPS mengambil alih Beranda seketika, '
      'dan Beranda kembali ke preferensi saat sakelar dimatikan', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      'rp_preferensi_wilayah_account_id:uji': jsonEncode({
        'nama': 'Surabaya',
        'provinsi': 'Jawa Timur',
      }),
    });
    useTallSurface(tester);

    // `batas.json` (±2 MB) tidak selesai dimuat di dalam zona fake-async,
    // jadi dibaca lewat runAsync lalu disuntik; logika poligonnya tetap asli.
    final batas = await tester.runAsync(WilayahService.loadBatas);
    final container = ProviderContainer(
      overrides: [
          accountScopeProvider.overrideWithValue("id:uji"),
        locationServiceProvider.overrideWithValue(_GpsMalang()),
        batasWilayahProvider.overrideWith((ref) => Future.value(batas)),
      ],
    );
    addTearDown(container.dispose);

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(home: PredictionFormScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Surabaya, Jawa Timur'), findsOneWidget);

    // Nyalakan prioritas GPS di Pengaturan → form prediksi ikut posisi perangkat.
    await container.read(gpsPriorityProvider.notifier).setPriority(true);
    await tester.pumpAndSettle();
    expect(find.text('Malang, Jawa Timur'), findsOneWidget);

    // Matikan → Beranda kembali mengikuti preferensi tersimpan.
    await container.read(gpsPriorityProvider.notifier).setPriority(false);
    await tester.pumpAndSettle();
    expect(find.text('Surabaya, Jawa Timur'), findsOneWidget);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/auth_fakes.dart';

const _allSeen = <String, Object>{
  'rp_tutorial_v1_beranda': true,
  'rp_tutorial_v1_riwayat': true,
  'rp_tutorial_v1_profil': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets('Panduan muncul sekali di tiap halaman dan bisa dilewati', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    // Beranda: tiga langkah, selesai sampai akhir.
    tester.appRouter.go('/beranda');
    await tester.pumpAndSettle();
    expect(find.text('Panduan Beranda'), findsOneWidget);
    expect(find.text('Cari sesuai budget'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Prediksi harga properti'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Buka hasil sebelumnya'), findsOneWidget);

    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Panduan Beranda'), findsNothing);

    // Riwayat: lewati, status tetap tersimpan.
    tester.appRouter.go('/riwayat');
    await tester.pumpAndSettle();
    expect(find.text('Panduan Riwayat'), findsOneWidget);
    expect(find.text('Riwayat tersimpan otomatis'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Panduan Riwayat'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('rp_tutorial_v1_beranda'), isTrue);
    expect(prefs.getBool('rp_tutorial_v1_riwayat'), isTrue);

    // Kembali ke Beranda: panduan tidak muncul lagi.
    tester.appRouter.go('/beranda');
    await tester.pumpAndSettle();
    expect(find.text('Panduan Beranda'), findsNothing);
  });

  testWidgets(
    'Panduan diputar ulang dari tombol bantuan di Beranda dan teks Profil sesuai',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allSeen);
      useTallSurface(tester);

      await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

      // Karena sudah pernah dilihat, panduan otomatis tidak muncul di Beranda maupun Profil.
      expect(find.text('Panduan Beranda'), findsNothing);

      await tester.tap(find.byTooltip('Panduan aplikasi'));
      await tester.pumpAndSettle();

      expect(
        find.text('Putar ulang panduan singkat untuk tiap halaman.'),
        findsOneWidget,
      );
      expect(
        find.text('Kartu profil, pengaturan aplikasi, dan bantuan.'),
        findsOneWidget,
      );

      await tester.tap(find.text('Panduan Profil'));
      await tester.pumpAndSettle();

      expect(find.text('Panduan Profil'), findsOneWidget);
      expect(find.text('Kelola profil'), findsOneWidget);

      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Atur tema dan GPS'), findsOneWidget);

      await tester.tap(find.text('Lanjut'));
      await tester.pumpAndSettle();
      expect(find.text('Bantuan dan ketentuan'), findsOneWidget);

      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan Profil'), findsNothing);

      // Putar ulang panduan halaman lain tetap berfungsi dari tombol yang sama.
      await tester.tap(find.byTooltip('Panduan aplikasi'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Panduan Riwayat'));
      await tester.pumpAndSettle();

      expect(find.text('Panduan Riwayat'), findsOneWidget);
      expect(find.text('Riwayat tersimpan otomatis'), findsOneWidget);

      await tester.tap(find.text('Lewati'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan Riwayat'), findsNothing);

      // Tab Profil tidak lagi menampilkan menu 'Panduan aplikasi' dan tidak auto-popup.
      tester.appRouter.go('/profil');
      await tester.pumpAndSettle();
      expect(find.text('Panduan Profil'), findsNothing);
      expect(find.text('Panduan aplikasi'), findsNothing);
    },
  );
}

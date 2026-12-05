import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support/auth_fakes.dart';

const _allSeen = <String, Object>{
  'rp_tutorial_v2_beranda': true,
  'rp_tutorial_v2_riwayat': true,
  'rp_tutorial_v2_profil': true,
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
    expect(find.text('Tentukan lokasi'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Isi detail properti'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Hitung valuasi'), findsOneWidget);

    await tester.tap(find.text('Selesai'));
    await tester.pumpAndSettle();
    expect(find.text('Panduan Beranda'), findsNothing);

    // Riwayat: lewati, status tetap tersimpan.
    tester.appRouter.go('/riwayat');
    await tester.pumpAndSettle();
    expect(find.text('Panduan Riwayat'), findsOneWidget);
    expect(find.text('Cari lebih cepat'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Panduan Riwayat'), findsNothing);

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('rp_tutorial_v2_beranda'), isTrue);
    expect(prefs.getBool('rp_tutorial_v2_riwayat'), isTrue);

    // Kembali ke Beranda: panduan tidak muncul lagi.
    tester.appRouter.go('/beranda');
    await tester.pumpAndSettle();
    expect(find.text('Panduan Beranda'), findsNothing);
  });

  testWidgets('Panduan tidak memblur layar dan kartu mengikuti fiturnya', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());
    tester.appRouter.go('/beranda');
    await tester.pumpAndSettle();

    // Regresi: latar tidak boleh di-blur lagi (dulu memakai BackdropFilter
    // sehingga fitur di belakang panduan tidak terlihat).
    expect(find.byType(BackdropFilter), findsNothing);

    // Langkah 3 menyorot tombol hitung; kartu harus menempel di bawahnya,
    // bukan di tengah layar.
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    final tombol = tester.getRect(
      find.ancestor(
        of: find.text('Hitung Valuasi Sekarang'),
        matching: find.byType(FilledButton),
      ),
    );
    final judulKartu = tester.getRect(find.text('Hitung valuasi'));

    expect(
      judulKartu.top,
      greaterThan(tombol.bottom),
      reason: 'kartu panduan harus berada di bawah tombol yang disorot',
    );
    expect(
      judulKartu.top - tombol.bottom,
      lessThan(140),
      reason: 'kartu harus menempel dekat sorotan, bukan jauh di bawah',
    );

    // Kartu sejajar horizontal dengan targetnya (di-clamp ke padding layar).
    expect(judulKartu.center.dx, closeTo(tombol.center.dx, 60));
  });

  testWidgets('Anchor yang tidak ada tetap menampilkan kartu di tengah', (
    tester,
  ) async {
    // Hanya panduan Riwayat yang belum dilihat, supaya tidak ada dialog
    // panduan Beranda yang menghalangi.
    SharedPreferences.setMockInitialValues({
      'rp_tutorial_v2_beranda': true,
      'rp_tutorial_v2_profil': true,
    });
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    // Riwayat kosong: tidak ada kartu riwayat untuk disorot, jadi langkah
    // ketiga memakai fallback tanpa sorotan — panduan tidak boleh hilang.
    tester.appRouter.go('/riwayat');
    await tester.pumpAndSettle();

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();

    expect(find.text('Buka lagi hasil lama'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Panduan Profil tampil dan bisa diputar ulang dari menu', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_allSeen);
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    tester.appRouter.go('/profil');
    await tester.pumpAndSettle();

    // Karena sudah pernah dilihat, panduan otomatis tidak muncul.
    expect(find.text('Panduan Profil'), findsNothing);

    await tester.ensureVisible(find.text('Panduan Aplikasi'));
    await tester.tap(find.text('Panduan Aplikasi'));
    await tester.pumpAndSettle();

    expect(
      find.text('Putar ulang panduan singkat untuk tiap halaman.'),
      findsOneWidget,
    );

    await tester.tap(find.text('Panduan Riwayat'));
    await tester.pumpAndSettle();

    expect(find.text('Panduan Riwayat'), findsOneWidget);
    expect(find.text('Cari lebih cepat'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Saring dengan satu tombol'), findsOneWidget);

    await tester.tap(find.text('Lewati'));
    await tester.pumpAndSettle();
    expect(find.text('Panduan Riwayat'), findsNothing);
  });

  testWidgets('Memutar ulang panduan membuka halaman yang dijelaskan', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_allSeen);
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    tester.appRouter.go('/profil');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Panduan Aplikasi'));
    await tester.tap(find.text('Panduan Aplikasi'));
    await tester.pumpAndSettle();

    // Panduan Beranda diputar dari Profil: aplikasi harus pindah ke Beranda
    // dulu supaya kartu bisa menempel pada widget yang disorot.
    await tester.tap(find.text('Panduan Beranda'));
    await tester.pumpAndSettle();

    expect(tester.appRouter.state.uri.path, '/beranda');
    expect(find.text('Tentukan lokasi'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}

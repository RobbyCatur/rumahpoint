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
    expect(find.text('Prediksi harga rumah'), findsOneWidget);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Cari rumah dari budget'), findsOneWidget);
    expect(find.textContaining('isi budget dan lokasi'), findsOneWidget);
    expect(find.textContaining('kondisi'), findsNothing);

    await tester.tap(find.text('Lanjut'));
    await tester.pumpAndSettle();
    expect(find.text('Lihat hasil terakhir'), findsOneWidget);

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

  testWidgets('Panduan menyorot fitur, bukan memblur layar', (tester) async {
    SharedPreferences.setMockInitialValues({});
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());
    tester.appRouter.go('/beranda');
    await tester.pumpAndSettle();

    // Regresi: latar tidak boleh di-blur (dulu memakai BackdropFilter
    // sehingga fitur di belakang panduan tidak terlihat).
    expect(find.byType(BackdropFilter), findsNothing);
    expect(find.text('Prediksi harga rumah'), findsOneWidget);

    // Kartu panduan harus menempel di bawah kartu cek harga yang disorot,
    // bukan melayang di tengah layar.
    final target = tester.getRect(find.text('Cek harga rumah'));
    final judulKartu = tester.getRect(find.text('Prediksi harga rumah'));

    expect(
      judulKartu.top,
      greaterThan(target.bottom),
      reason: 'kartu panduan harus berada di bawah fitur yang disorot',
    );
    expect(
      judulKartu.top - target.bottom,
      lessThan(200),
      reason: 'kartu harus menempel dekat sorotan, bukan jauh di bawah',
    );
    // Kartu cek harga selebar layar, jadi sorotannya berpusat di layar: kartu
    // panduan juga harus ikut berpusat, bukan menempel ke teks (teksnya rata
    // kiri di dalam kartu).
    final layar = MediaQuery.of(
      tester.element(find.text('Prediksi harga rumah')),
    ).size;
    expect(judulKartu.center.dx, closeTo(layar.width / 2, 8));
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

  testWidgets(
    'Panduan Profil diputar ulang dari Beranda dan mengikuti layar baru',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allSeen);
      useTallSurface(tester);

      await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

      // Menu panduan tidak lagi ada di Profil; tombol bantuan ada di Beranda.
      tester.appRouter.go('/profil');
      await tester.pumpAndSettle();
      expect(find.text('Panduan aplikasi'), findsNothing);

      tester.appRouter.go('/beranda');
      await tester.pumpAndSettle();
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
      expect(find.text('Lihat bantuan dan kebijakan'), findsOneWidget);
      expect(find.textContaining('Bantuan atau Ketentuan'), findsOneWidget);
      expect(find.textContaining('pertanyaan umum, kontak'), findsOneWidget);
      expect(find.textContaining('Bantuan dan ketentuan'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Selesai'));
      await tester.pumpAndSettle();
      expect(find.text('Panduan Profil'), findsNothing);
    },
  );

  testWidgets('Memutar ulang panduan membuka halaman yang dijelaskan', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues(_allSeen);
    useTallSurface(tester);

    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    await tester.tap(find.byTooltip('Panduan aplikasi'));
    await tester.pumpAndSettle();

    // Panduan Riwayat diputar dari Beranda: aplikasi harus pindah ke Riwayat
    // dulu supaya kartu bisa menempel pada widget yang disorot.
    await tester.tap(find.text('Panduan Riwayat'));
    await tester.pumpAndSettle();

    expect(tester.appRouter.state.uri.path, '/riwayat');
    expect(find.text('Cari lebih cepat'), findsOneWidget);
    expect(find.byType(BackdropFilter), findsNothing);
  });
}

import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/core/ui/app_widgets.dart';

import 'support/auth_fakes.dart';

/// Tutorial otomatis dimatikan agar test lama tidak tertutup popup panduan.
const _tutorialSeen = <String, Object>{
  'rp_tutorial_v2_beranda': true,
  'rp_tutorial_v2_riwayat': true,
  'rp_tutorial_v2_profil': true,
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Surface tinggi agar seluruh konten ListView beranda ter-build.
  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> bukaLogin(WidgetTester tester) async {
    await tester.scrollUntilVisible(find.text('Mulai Sekarang'), 250);
    await tester.tap(find.text('Mulai Sekarang'));
    await tester.pumpAndSettle();
  }

  testWidgets('Onboarding menjelaskan RumahPoint dan menuju login', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    await pumpAplikasi(tester);

    expect(find.text('Selamat datang di RumahPoint'), findsOneWidget);
    expect(find.text('Prediksi harga properti'), findsOneWidget);
    expect(find.text('Mulai Sekarang'), findsOneWidget);

    await bukaLogin(tester);
    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(
      find.text(
        'Masuk/Daftar untuk mulai memprediksi harga rumah sesuai budget',
      ),
      findsOneWidget,
    );
  });

  testWidgets('Rute terproteksi tanpa sesi dialihkan ke Login', (
    WidgetTester tester,
  ) async {
    await pumpAplikasi(tester);

    tester.appRouter.go('/riwayat');
    await tester.pumpAndSettle();

    expect(find.text('Selamat Datang'), findsOneWidget);
    expect(find.text('Riwayat'), findsNothing);
  });

  testWidgets('Login mengirim kredensial ke backend dan membuka Beranda', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = await pumpAplikasi(tester);
    await bukaLogin(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat email'),
      'budi@rumahpoint.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      'rahasia123',
    );
    await tester.tap(find.widgetWithText(AppButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(fake.loginCalls, 1);
    expect(fake.lastEmail, 'budi@rumahpoint.id');
    expect(fake.lastPassword, 'rahasia123');
    expect(find.text('Selamat Datang'), findsNothing);
    expect(find.text('Cari dari budget'), findsOneWidget);
  });

  testWidgets('Login gagal menampilkan pesan dari server dan tetap di form', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = FakeAuthRepository(
      loginFailure: const NetworkFailure('email atau kata sandi salah'),
    );
    await pumpAplikasi(tester, auth: fake);
    await bukaLogin(tester);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat email'),
      'budi@rumahpoint.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      'salahsekali',
    );
    await tester.tap(find.widgetWithText(AppButton, 'Masuk'));
    await tester.pumpAndSettle();

    expect(find.text('email atau kata sandi salah'), findsOneWidget);
    expect(find.text('Selamat Datang'), findsOneWidget);
  });

  testWidgets('Daftar akun mengirim kode verifikasi lalu membuka Beranda', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = await pumpAplikasi(tester);
    await bukaLogin(tester);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'budi.santoso',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat email'),
      'budi@rumahpoint.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      'rahasia123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Konfirmasi kata sandi'),
      'rahasia123',
    );
    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();

    expect(fake.registerCalls, 1);
    expect(fake.lastUsername, 'budi.santoso');
    expect(find.text('Verifikasi Email'), findsOneWidget);
    expect(
      find.textContaining('Kode 6 digit terkirim ke budi@rumahpoint.id'),
      findsOneWidget,
    );

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kode verifikasi'),
      '123456',
    );
    await tester.tap(find.text('Verifikasi'));
    await tester.pumpAndSettle();

    expect(fake.verifyCalls, 1);
    expect(fake.lastCode, '123456');
    expect(find.text('Cari dari budget'), findsOneWidget);
  });

  testWidgets('Kode verifikasi salah menampilkan pesan dari server', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = FakeAuthRepository(
      verifyFailure: const NetworkFailure('Kode tidak cocok.'),
    );
    await pumpAplikasi(tester, auth: fake);
    await bukaLogin(tester);

    await tester.tap(find.text('Daftar'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Username'),
      'budi.santoso',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat email'),
      'budi@rumahpoint.id',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi'),
      'rahasia123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Konfirmasi kata sandi'),
      'rahasia123',
    );
    await tester.tap(find.text('Buat akun'));
    await tester.pumpAndSettle();

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kode verifikasi'),
      '000000',
    );
    await tester.tap(find.text('Verifikasi'));
    await tester.pumpAndSettle();

    expect(find.text('Kode tidak cocok.'), findsOneWidget);
    expect(find.text('Verifikasi Email'), findsOneWidget);
  });

  testWidgets('Login Google memakai GoogleSignIn lalu membuka Beranda', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = await pumpAplikasi(tester);
    await bukaLogin(tester);

    await tester.tap(find.text('Masuk dengan Google'));
    await tester.pumpAndSettle();

    expect(fake.googleCalls, 1);
    expect(find.text('Cari dari budget'), findsOneWidget);
  });

  testWidgets('Lupa password meminta kode lalu menyimpan sandi baru', (
    WidgetTester tester,
  ) async {
    useTallSurface(tester);
    final fake = await pumpAplikasi(tester);
    await bukaLogin(tester);

    await tester.tap(find.text('Lupa kata sandi?'));
    await tester.pumpAndSettle();
    expect(find.text('Lupa kata sandi'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Alamat email'),
      'budi@rumahpoint.id',
    );
    await tester.tap(find.text('Kirim kode'));
    await tester.pumpAndSettle();

    expect(fake.resetRequestCalls, 1);
    expect(find.text('Masukkan kode dan sandi baru'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kode reset'),
      '654321',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Kata sandi baru'),
      'sandi-baru-123',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Konfirmasi kata sandi baru'),
      'sandi-baru-123',
    );
    await tester.tap(find.text('Simpan sandi'));
    await tester.pumpAndSettle();

    expect(fake.resetPasswordCalls, 1);
    expect(fake.lastCode, '654321');
    expect(find.text('Sandi berhasil diganti'), findsOneWidget);
  });

  testWidgets('Logout membersihkan sesi dan kembali ke onboarding', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(_tutorialSeen);
    useTallSurface(tester);
    final fake = await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    tester.appRouter.go('/profil');
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.text('Keluar dari akun'));
    await tester.tap(find.text('Keluar dari akun'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keluar'));
    await tester.pumpAndSettle();

    expect(fake.logoutCalls, 1);
    expect(find.text('Selamat datang di RumahPoint'), findsOneWidget);
    expect(find.text('Keluar dari akun'), findsNothing);
  });

  testWidgets('Beranda membuka fitur budget dan prediksi dari dua kartu', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(_tutorialSeen);
    useTallSurface(tester);
    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    expect(find.text('Cari dari budget'), findsOneWidget);
    expect(find.text('Cek harga rumah'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Cek harga rumah')).dy,
      lessThan(tester.getTopLeft(find.text('Cari dari budget')).dy),
    );
    final kartuCekHarga = tester.widget<AppCard>(
      find
          .ancestor(
            of: find.text('Cek harga rumah'),
            matching: find.byType(AppCard),
          )
          .first,
    );
    final kartuBudget = tester.widget<AppCard>(
      find
          .ancestor(
            of: find.text('Cari dari budget'),
            matching: find.byType(AppCard),
          )
          .first,
    );
    expect(kartuCekHarga.variant, AppCardVariant.highlight);
    expect(kartuBudget.variant, AppCardVariant.plain);
    expect(find.byType(TextField), findsNothing);
    expect(find.text('Beranda'), findsOneWidget);
    expect(find.text('Riwayat'), findsOneWidget);
    await tester.tap(find.text('Cari dari budget'));
    await tester.pumpAndSettle();
    expect(find.text('Cari dari budget'), findsOneWidget);
    tester.appRouter.pop();
    await tester.pumpAndSettle();
    tester.appRouter.push('/prediksi');
    await tester.pumpAndSettle();
    expect(find.text('Isi data properti'), findsOneWidget);
    expect(find.text('Kondisi bangunan'), findsNothing);
    expect(find.text('Baru'), findsNothing);
    expect(find.text('Bekas'), findsNothing);
  });

  testWidgets('Draft tersimpan otomatis dan dimuat kembali saat restart', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(_tutorialSeen);
    useTallSurface(tester);
    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    // Ubah input: ketik luas float (koma) & stepper manual.
    tester.appRouter.push('/prediksi');
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '120'), '120,5');
    await tester.enterText(find.widgetWithText(TextField, '3'), '4');
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final draft = Map<String, dynamic>.from(
      jsonDecode(
        prefs.getString('rp_draft_account_email:YnVkaUBydW1haHBvaW50Lmlk')!,
      ),
    );
    expect(draft['lt'], 120.5);
    expect(draft['kamar'], 4);

    // Simulasi restart app: widget tree dibangun ulang dari draft tersimpan.
    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    tester.appRouter.push('/prediksi');
    await tester.pumpAndSettle();
    expect(find.widgetWithText(TextField, '120,5'), findsOneWidget);
    expect(find.widgetWithText(TextField, '4'), findsOneWidget);
  });

  testWidgets('Input manual di-clamp ke rentang yang valid', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues(_tutorialSeen);
    useTallSurface(tester);
    await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

    // Luas di atas maksimum → clamp 500. Stepper di atas maksimum → clamp 8/6.
    tester.appRouter.push('/prediksi');
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, '120'), '9999');
    await tester.enterText(find.widgetWithText(TextField, '3'), '99');
    await tester.enterText(find.widgetWithText(TextField, '2'), '99');
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    final draft = Map<String, dynamic>.from(
      jsonDecode(
        prefs.getString('rp_draft_account_email:YnVkaUBydW1haHBvaW50Lmlk')!,
      ),
    );
    expect(draft['lt'], 500.0);
    expect(draft['kamar'], 8);
    expect(draft['kamarMandi'], 6);
  });

  testWidgets(
    'Picker wilayah: provinsi tampil tanpa overflow, navigasi ke kab/kota',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues(_tutorialSeen);
      useTallSurface(tester);
      await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

      // Buka bottom sheet pemilih wilayah.
      tester.appRouter.push('/prediksi');
      await tester.pumpAndSettle();
      await tester.tap(find.text('Pilih kabupaten/kota'));
      await tester.pumpAndSettle();

      // Langkah 1: daftar provinsi (subtitle "N kab/kota" tidak overflow).
      expect(find.text('Pilih provinsi'), findsOneWidget);
      expect(find.text('Aceh'), findsOneWidget);
      expect(find.text('Jawa Barat'), findsWidgets);
      expect(tester.takeException(), isNull);

      // Langkah 2: masuk ke kab/kota Jawa Barat.
      await tester.tap(find.text('Jawa Barat').first);
      await tester.pumpAndSettle();
      expect(find.text('Bekasi'), findsOneWidget);

      // Pilih Bekasi → sheet tertutup, label form terisi.
      await tester.tap(find.text('Bekasi'));
      await tester.pumpAndSettle();
      expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);

      // Pilihan manual di Beranda bersifat sementara (satu sesi): draft hanya
      // menampung angka, wilayah tetap bersumber dari preferensi Profil.
      final prefs = await SharedPreferences.getInstance();
      final draft = Map<String, dynamic>.from(
        jsonDecode(
          prefs.getString('rp_draft_account_email:YnVkaUBydW1haHBvaW50Lmlk')!,
        ),
      );
      expect(draft.containsKey('kabKota'), isFalse);
      expect(draft['lt'], 120.0);
    },
  );
}

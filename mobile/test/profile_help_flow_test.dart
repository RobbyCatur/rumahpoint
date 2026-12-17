import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/core/storage_keys.dart';
import 'package:rumahpoint/core/ui/app_widgets.dart';
import 'package:rumahpoint/features/auth/presentation/providers/auth_providers.dart';
import 'package:rumahpoint/features/user/domain/repositories/user_repository.dart';
import 'package:rumahpoint/features/user/presentation/providers/user_providers.dart';
import 'package:rumahpoint/features/user/presentation/screens/contact_us_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/personal_info_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/profile_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/settings_screen.dart';
import 'package:rumahpoint/screens/disclaimer_screen.dart';
import 'package:rumahpoint/screens/faq_screen.dart';
import 'package:rumahpoint/screens/privacy_screen.dart';
import 'package:rumahpoint/screens/report_issue_screen.dart';
import 'package:rumahpoint/screens/terms_screen.dart';
import 'package:rumahpoint/theme.dart';

import 'support/auth_fakes.dart';

const _allTutorialSeen = <String, Object>{
  'rp_tutorial_v2_beranda': true,
  'rp_tutorial_v2_riwayat': true,
  'rp_tutorial_v2_profil': true,
};

class _FakeUserRepository implements UserRepository {
  @override
  Future<String?> getProfilePhoto() async => null;

  @override
  Future<Failure?> updateProfilePhoto(String? avatarBase64) async => null;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void useTallSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  testWidgets(
    'Navigasi ProfileScreen → seluruh 5 sub-halaman + ReportIssueScreen dan kembali',
    (tester) async {
      useTallSurface(tester);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository.masuk(),
            ),
            userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Bantuan dan ketentuan'), findsNothing);
      expect(find.text('Bantuan'), findsOneWidget);
      expect(find.text('Ketentuan'), findsOneWidget);

      // 1. Pertanyaan umum (FaqScreen) + expand item + FAQ akun.
      await tester.ensureVisible(find.text('Pertanyaan umum'));
      await tester.tap(find.text('Pertanyaan umum'));
      await tester.pumpAndSettle();
      expect(find.byType(FaqScreen), findsOneWidget);
      expect(
        find.textContaining('Preferensi wilayah', skipOffstage: false),
        findsNothing,
      );
      expect(
        find.textContaining('Panduan aplikasi', skipOffstage: false),
        findsNothing,
      );
      expect(
        find.textContaining('Kelompok 5', skipOffstage: false),
        findsNothing,
      );

      final sumberFaq = find.text('Dari mana sumber data properti di RumahPoint?');
      expect(sumberFaq, findsOneWidget);
      await tester.tap(sumberFaq);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('rumahpoint.soraven.web.id/dokumentasi'),
        findsOneWidget,
      );

      final faqItem = find.text(
        'Bagaimana cara membuat akun atau masuk ke RumahPoint?',
      );
      await tester.scrollUntilVisible(faqItem, 250);
      await tester.tap(faqItem);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('kode verifikasi 6 digit'),
        findsOneWidget,
      );

      final footerFaq = find.text('RumahPoint v1.0.1 © 2026 PBL TI Polinema');
      await tester.scrollUntilVisible(footerFaq, 250);
      expect(footerFaq, findsOneWidget);
      expect(
        find.textContaining('Kelompok 5', skipOffstage: false),
        findsNothing,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      // 2. Tentang dan kontak (ContactUsScreen) → ReportIssueScreen → kembali.
      await tester.ensureVisible(find.text('Tentang dan kontak'));
      await tester.tap(find.text('Tentang dan kontak'));
      await tester.pumpAndSettle();
      expect(find.byType(ContactUsScreen), findsOneWidget);

      await tester.scrollUntilVisible(
        find.text('Siapkan laporan masalah'),
        250,
      );
      await tester.tap(find.text('Siapkan laporan masalah'));
      await tester.pumpAndSettle();
      expect(find.byType(ReportIssueScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ContactUsScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      // 3. Syarat dan ketentuan (TermsScreen) — tanpa teks stale.
      await tester.ensureVisible(find.text('Syarat dan ketentuan'));
      await tester.tap(find.text('Syarat dan ketentuan'));
      await tester.pumpAndSettle();
      expect(find.byType(TermsScreen), findsOneWidget);
      expect(find.text('Terakhir diperbarui Desember 2026'), findsOneWidget);
      expect(
        find.textContaining('preferensi wilayah', skipOffstage: false),
        findsNothing,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      // 4. Kebijakan privasi (PrivacyScreen).
      await tester.ensureVisible(find.text('Kebijakan privasi'));
      await tester.tap(find.text('Kebijakan privasi'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsOneWidget);
      expect(find.text('Terakhir diperbarui Desember 2026'), findsOneWidget);
      expect(
        find.textContaining('Lokasi perkiraan perangkat', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('informasi akun Google', skipOffstage: false),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      // 5. Disclaimer estimasi (DisclaimerScreen).
      await tester.ensureVisible(find.text('Disclaimer estimasi'));
      await tester.tap(find.text('Disclaimer estimasi'));
      await tester.pumpAndSettle();
      expect(find.byType(DisclaimerScreen), findsOneWidget);
      expect(
        find.textContaining('Tentang Perkiraan Harga', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('kondisi fisik bangunan', skipOffstage: false),
        findsNothing,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Integrasi shell GoRouter: sub-halaman bantuan dan ketentuan terbuka di rootNavigator tanpa NavigationBar dan kembali ke Profil',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.ensureVisible(find.text('Pertanyaan umum'));
      await tester.tap(find.text('Pertanyaan umum'));
      await tester.pumpAndSettle();
      expect(find.byType(FaqScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      expect(find.byTooltip('Kembali'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Verifikasi tombol Back sistem Android (didPopRoute) juga menutup sub-layar Ketentuan.
      await tester.ensureVisible(find.text('Disclaimer estimasi'));
      await tester.tap(find.text('Disclaimer estimasi'));
      await tester.pumpAndSettle();
      expect(find.byType(DisclaimerScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
    },
  );

  testWidgets(
    'ProfileScreen merender tanpa overflow di layar sempit dan skala teks besar pada mode terang dan gelap',
    (tester) async {
      tester.view.physicalSize = const Size(360, 640);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      for (final theme in [buildAppTheme(), buildDarkTheme()]) {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              authRepositoryProvider.overrideWithValue(
                FakeAuthRepository.masuk(),
              ),
              userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
            ],
            child: MaterialApp(
              theme: theme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(1.25),
                ),
                child: child!,
              ),
              home: const ProfileScreen(),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Budi Santoso'), findsOneWidget);
        expect(find.text('Bantuan'), findsOneWidget);
        expect(find.text('Pertanyaan umum'), findsOneWidget);

        final scrollable = find.byType(Scrollable).first;
        await tester.scrollUntilVisible(
          find.text('RumahPoint 1.0.1'),
          180,
          scrollable: scrollable,
        );
        await tester.pumpAndSettle();

        expect(tester.takeException(), isNull);
        expect(find.text('Ketentuan'), findsOneWidget);
        expect(find.text('Disclaimer estimasi'), findsOneWidget);
        expect(find.text('Keluar dari akun'), findsOneWidget);
        expect(find.text('RumahPoint 1.0.1'), findsOneWidget);
      }
    },
  );

  testWidgets(
    'PersonalInfoScreen menampilkan dialog sukses ganti sandi sebelum mengarahkan ke Login',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      final fake = await pumpAplikasi(
        tester,
        auth: FakeAuthRepository.masuk(),
      );

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Budi Santoso'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(
        find.textContaining('yang masuk dengan Google'),
        findsOneWidget,
      );

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sandi lama'),
        'sandi-lama-123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sandi baru'),
        'sandi-baru-123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi sandi baru'),
        'sandi-baru-123',
      );
      await tester.scrollUntilVisible(
        find.text('Simpan sandi baru'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(AppPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Simpan sandi baru'));
      await tester.pumpAndSettle();

      expect(fake.changePasswordCalls, 1);
      expect(fake.lastPassword, 'sandi-lama-123');
      expect(fake.lastNewPassword, 'sandi-baru-123');

      // Dialog harus tampil lebih dulu sebelum sesi dibersihkan ke /login.
      expect(find.text('Sandi berhasil diganti'), findsOneWidget);
      expect(find.text('Selamat Datang'), findsNothing);
      expect(find.text('Selamat datang di RumahPoint'), findsNothing);

      await tester.tap(find.text('Mengerti'));
      await tester.pumpAndSettle();

      expect(find.text('Selamat Datang'), findsOneWidget);
      expect(find.text('Selamat datang di RumahPoint'), findsNothing);
    },
  );

  testWidgets(
    'PersonalInfoScreen menampilkan error saat ganti sandi gagal dan mempertahankan sesi aktif',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      final fake = FakeAuthRepository.masuk()
        ..changePasswordFailure = const NetworkFailure('kata sandi lama salah');
      await pumpAplikasi(tester, auth: fake);

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Budi Santoso'));
      await tester.pumpAndSettle();

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sandi lama'),
        'sandi-salah',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Sandi baru'),
        'sandi-baru-123',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Ulangi sandi baru'),
        'sandi-baru-123',
      );
      await tester.scrollUntilVisible(
        find.text('Simpan sandi baru'),
        250,
        scrollable: find
            .descendant(
              of: find.byType(AppPage),
              matching: find.byType(Scrollable),
            )
            .first,
      );
      await tester.tap(find.text('Simpan sandi baru'));
      await tester.pumpAndSettle();

      expect(fake.changePasswordCalls, 1);
      expect(find.text('kata sandi lama salah'), findsOneWidget);
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(find.text('Sandi berhasil diganti'), findsNothing);
    },
  );

  testWidgets(
    'gpsPriorityProvider menyimpan perubahan dari SettingsScreen ke SharedPreferences dan memuat ulang pada sesi baru',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      useTallSurface(tester);

      final container = ProviderContainer();
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(container.read(gpsPriorityProvider), isFalse);
      await tester.tap(find.byType(Switch));
      await tester.pumpAndSettle();

      expect(container.read(gpsPriorityProvider), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool(StorageKeys.gpsPriority), isTrue);

      // Simulasi app dibuka ulang dengan ProviderContainer baru.
      final containerBaru = ProviderContainer();
      addTearDown(containerBaru.dispose);
      expect(containerBaru.read(gpsPriorityProvider), isFalse);
      await tester.runAsync(() async {
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      expect(containerBaru.read(gpsPriorityProvider), isTrue);
    },
  );

  testWidgets(
    'ContactUsScreen menampilkan alamat web proyek dan menyalin ke clipboard',
    (tester) async {
      useTallSurface(tester);
      String? copiedText;
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
        if (call.method == 'Clipboard.setData') {
          copiedText = (call.arguments as Map<dynamic, dynamic>)['text']
              ?.toString();
        }
        return null;
      });
      addTearDown(
        () => messenger.setMockMethodCallHandler(SystemChannels.platform, null),
      );

      await tester.pumpWidget(
        MaterialApp(theme: buildAppTheme(), home: const ContactUsScreen()),
      );
      await tester.pumpAndSettle();

      expect(find.text('Situs web proyek'), findsOneWidget);
      expect(find.text('https://rumahpoint.soraven.web.id'), findsOneWidget);

      await tester.scrollUntilVisible(find.text('Salin alamat web'), 250);
      await tester.tap(find.text('Salin alamat web'));
      await tester.pumpAndSettle();

      expect(find.text('Alamat web disalin.'), findsOneWidget);
      expect(copiedText, 'https://rumahpoint.soraven.web.id');
    },
  );

  testWidgets(
    'PersonalInfoScreen memvalidasi form ubah nama, menampilkan galat 409 di form, dan mengizinkan perubahan kapitalisasi',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      final fake = FakeAuthRepository.masuk(
        nama: 'ratna',
        email: 'ratna@rumahpoint.id',
      );
      await pumpAplikasi(tester, auth: fake);

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ratna'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(find.textContaining('Nama dan email'), findsNothing);
      expect(
        find.textContaining('Email mengikuti data akun'),
        findsOneWidget,
      );

      // Buka form ubah nama -> isi awal = nama saat ini.
      await tester.tap(find.text('Ubah'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(TextFormField, 'ratna'), findsOneWidget);

      // Nama tidak berubah (hanya spasi tepi) -> tutup tanpa request.
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        '  ratna  ',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();
      expect(fake.updateUsernameCalls, 0);
      expect(find.text('Simpan nama'), findsNothing);

      // Validasi format klien: terlalu pendek & spasi di tengah.
      await tester.tap(find.text('Ubah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        'ab',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();
      expect(find.text('Nama harus 3–30 karakter'), findsOneWidget);
      expect(fake.updateUsernameCalls, 0);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        'ratna sari',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();
      expect(
        find.text('Gunakan huruf, angka, titik, _ atau - tanpa spasi'),
        findsOneWidget,
      );
      expect(fake.updateUsernameCalls, 0);

      // Error server 409 tampil di dalam form tanpa mengetik ulang.
      fake.updateUsernameFailure = const NetworkFailure(
        'username sudah terdaftar',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        'budi',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();
      expect(fake.updateUsernameCalls, 1);
      expect(find.text('username sudah terdaftar'), findsOneWidget);
      expect(find.widgetWithText(TextFormField, 'budi'), findsOneWidget);

      // Ubah kapitalisasi saja ("ratna" -> "Ratna") tetap dikirim & berhasil.
      fake.updateUsernameFailure = null;
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        'Ratna',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();

      expect(fake.updateUsernameCalls, 2);
      expect(fake.lastUsername, 'Ratna');
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(find.text('Nama berhasil diperbarui.'), findsOneWidget);
      expect(find.text('Ratna'), findsOneWidget);
    },
  );

  testWidgets(
    'Ubah nama di PersonalInfoScreen tidak terlempar oleh router dan langsung sinkron ke Profil serta Beranda',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      final fake = FakeAuthRepository.masuk(
        nama: 'ratna',
        email: 'ratna@rumahpoint.id',
      );
      await pumpAplikasi(tester, auth: fake);

      expect(find.textContaining('ratna'), findsOneWidget);

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ratna'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonalInfoScreen), findsOneWidget);

      await tester.tap(find.text('Ubah'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Nama akun'),
        '  ratna_baru  ',
      );
      await tester.tap(find.text('Simpan nama'));
      await tester.pumpAndSettle();

      // Tetap di PersonalInfoScreen (GoRouter tidak rebuilt ke /beranda).
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(find.text('ratna_baru'), findsOneWidget);
      expect(find.text('Nama berhasil diperbarui.'), findsOneWidget);

      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.text('ratna_baru'), findsOneWidget);

      await tester.tap(find.text('Beranda'));
      await tester.pumpAndSettle();
      expect(find.textContaining('ratna_baru'), findsOneWidget);
    },
  );
}

import 'package:flutter/material.dart';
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
import 'package:rumahpoint/features/user/presentation/screens/help_regulation_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/personal_info_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/profile_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/settings_screen.dart';
import 'package:rumahpoint/screens/disclaimer_screen.dart';
import 'package:rumahpoint/screens/faq_screen.dart';
import 'package:rumahpoint/screens/privacy_screen.dart';
import 'package:rumahpoint/screens/report_issue_screen.dart';
import 'package:rumahpoint/screens/terms_screen.dart';

import 'support/auth_fakes.dart';

const _allTutorialSeen = <String, Object>{
  'rp_tutorial_v1_beranda': true,
  'rp_tutorial_v1_riwayat': true,
  'rp_tutorial_v1_profil': true,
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
    'Navigasi ProfileScreen → HelpRegulationScreen → seluruh 5 sub-halaman + ReportIssueScreen dan kembali',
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

      await tester.tap(find.text('Bantuan dan ketentuan'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      // 1. Pertanyaan umum (FaqScreen) + expand item + FAQ akun.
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

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      // 2. Tentang dan kontak (ContactUsScreen) → ReportIssueScreen → kembali.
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
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      // 3. Syarat dan ketentuan (TermsScreen) — tanpa teks stale.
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
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      // 4. Kebijakan privasi (PrivacyScreen).
      await tester.tap(find.text('Kebijakan privasi'));
      await tester.pumpAndSettle();
      expect(find.byType(PrivacyScreen), findsOneWidget);
      expect(find.text('Terakhir diperbarui Desember 2026'), findsOneWidget);
      expect(
        find.textContaining('Lokasi perkiraan perangkat', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.textContaining('Google Sign-In', skipOffstage: false),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      // 5. Disclaimer estimasi (DisclaimerScreen).
      await tester.tap(find.text('Disclaimer estimasi'));
      await tester.pumpAndSettle();
      expect(find.byType(DisclaimerScreen), findsOneWidget);
      expect(
        find.textContaining('Cari dari budget', skipOffstage: false),
        findsOneWidget,
      );

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
    },
  );

  testWidgets(
    'Integrasi shell GoRouter: HelpRegulationScreen terbuka di rootNavigator tanpa NavigationBar dan kembali ke Profil',
    (tester) async {
      SharedPreferences.setMockInitialValues(_allTutorialSeen);
      useTallSurface(tester);
      await pumpAplikasi(tester, auth: FakeAuthRepository.masuk());

      await tester.tap(find.text('Profil'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      await tester.tap(find.text('Bantuan dan ketentuan'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsNothing);

      expect(find.byTooltip('Kembali'), findsOneWidget);
      await tester.tap(find.byTooltip('Kembali'));
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);

      // Verifikasi tombol Back sistem Android (didPopRoute) juga menutup sub-layar.
      await tester.tap(find.text('Bantuan dan ketentuan'));
      await tester.pumpAndSettle();
      expect(find.byType(HelpRegulationScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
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
        find.textContaining('Akun Google Sign-In memakai autentikasi Google'),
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
}

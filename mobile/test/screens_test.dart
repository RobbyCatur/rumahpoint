import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/features/auth/presentation/providers/auth_providers.dart';
import 'package:rumahpoint/features/prediction/domain/entities/prediction.dart';
import 'package:rumahpoint/features/prediction/domain/repositories/prediction_repository.dart';
import 'package:rumahpoint/features/prediction/domain/usecases/get_prediction_history.dart';
import 'package:rumahpoint/features/prediction/presentation/controllers/prediction_controller.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/user/domain/repositories/user_repository.dart';
import 'package:rumahpoint/features/user/presentation/providers/user_providers.dart';
import 'package:rumahpoint/features/user/presentation/screens/contact_us_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/personal_info_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/profile_screen.dart';
import 'package:rumahpoint/features/user/presentation/screens/settings_screen.dart';
import 'package:rumahpoint/screens/disclaimer_screen.dart';
import 'package:rumahpoint/screens/faq_screen.dart';
import 'package:rumahpoint/screens/history_screen.dart';
import 'package:rumahpoint/screens/privacy_screen.dart';
import 'package:rumahpoint/screens/result_screen.dart';
import 'package:rumahpoint/screens/terms_screen.dart';

import 'support/auth_fakes.dart';

/// Repository palsu: tidak menyentuh Dio/SharedPreferences.
class _FakeRepository implements PredictionRepository {
  @override
  Future<({Prediction? prediction, Failure? failure})> predict({
    required double luasM2,
    required double luasBangunan,
    required int jumlahKamar,
    required int jumlahKamarMandi,
    required int usiaBangunan,
    required String kondisi,
    required String lokasi,
    required String provinsi,
    required bool lokasiDidukung,
  }) async => (prediction: null, failure: null);

  @override
  Future<({List<Prediction> history, Failure? failure})> getHistory() async =>
      (history: const <Prediction>[], failure: null);

  @override
  Future<Failure?> saveHistory(List<Prediction> history) async => null;

  @override
  Future<Failure?> clearHistory() async => null;

  @override
  Future<Map<String, dynamic>?> loadDraft() async => null;

  @override
  Future<void> saveDraft(Map<String, dynamic> draft) async {}
}

final _fake = Prediction(
  luasM2: 120,
  luasBangunan: 98,
  jumlahKamar: 3,
  jumlahKamarMandi: 2,
  usiaBangunan: 10,
  kondisi: 'Bekas',
  lokasi: 'Jakarta Selatan',
  provinsi: 'DKI Jakarta',
  lokasiDidukung: true,
  estimasiHarga: 1520000000,
  estimasiString: 'Rp 1,52 Miliar',
  rentangBawah: 'Rp 1,14 Miliar',
  rentangAtas: 'Rp 1,90 Miliar',
  kategori: 'Mahal',
  confidence: 0.952,
  createdAt: DateTime(2025, 9, 12),
);

class _FakeController extends PredictionController {
  _FakeController(PredictionState seed)
    : super(_FakeRepository(), GetPredictionHistory(_FakeRepository())) {
    state = seed;
  }
}

class _FakeUserRepository implements UserRepository {
  @override
  Future<String?> getProfilePhoto() async => null;

  @override
  Future<Failure?> updateProfilePhoto(String? avatarBase64) async => null;
}

Widget _wrap(Widget child) {
  return ProviderScope(
    overrides: [
      predictionControllerProvider.overrideWith(
        (ref) =>
            _FakeController(PredictionState(current: _fake, history: [_fake])),
      ),
    ],
    child: MaterialApp(home: child),
  );
}

void main() {
  testWidgets('ResultScreen menampilkan harga, rentang, dan keyakinan', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const ResultScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Rp 1.520.000.000'), findsOneWidget);
    expect(
      find.text('Rentang Rp 1,14 Miliar sampai Rp 1,90 Miliar'),
      findsOneWidget,
    );
    expect(find.text('Tinggi · 95,2%'), findsOneWidget);
    expect(find.text('Di atas median'), findsOneWidget);
    expect(find.text('Jakarta Selatan, DKI Jakarta'), findsOneWidget);
    expect(find.text('Kondisi'), findsNothing);
  });

  testWidgets('HistoryScreen menampilkan kartu riwayat dan filter', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(const HistoryScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Jakarta Selatan, DKI Jakarta'), findsOneWidget);
    expect(find.text('Rp 1.520.000.000'), findsOneWidget);
    expect(find.text('1 dari 1 estimasi'), findsOneWidget);
    expect(find.text('Filter'), findsOneWidget);
    expect(find.text('120 m² · 3 KT · 2 KM'), findsOneWidget);
    expect(find.text('Mahal'), findsOneWidget);
    expect(find.text('Kondisi'), findsNothing);
    expect(find.byTooltip('Bagikan hasil'), findsOneWidget);
    expect(find.text('September 2025'), findsOneWidget);
  });

  testWidgets('HistoryScreen mengelompokkan per bulan dan filter kategori', (
    tester,
  ) async {
    final murahLama = Prediction(
      luasM2: 60,
      luasBangunan: 45,
      jumlahKamar: 2,
      jumlahKamarMandi: 1,
      usiaBangunan: 15,
      kondisi: 'Bekas',
      lokasi: 'Bekasi',
      provinsi: 'Jawa Barat',
      lokasiDidukung: true,
      estimasiHarga: 350000000,
      estimasiString: 'Rp 350 Juta',
      rentangBawah: '',
      rentangAtas: '',
      kategori: 'Murah',
      confidence: 0.9,
      createdAt: DateTime(2025, 8, 3),
    );

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          predictionControllerProvider.overrideWith(
            (ref) => _FakeController(
              PredictionState(current: _fake, history: [murahLama, _fake]),
            ),
          ),
        ],
        child: const MaterialApp(home: HistoryScreen()),
      ),
    );
    await tester.pumpAndSettle();

    // Dua grup bulan tampil beserta kategori masing-masing estimasi.
    expect(find.text('September 2025'), findsOneWidget);
    expect(find.text('Agustus 2025'), findsOneWidget);
    expect(find.text('2 dari 2 estimasi'), findsOneWidget);
    expect(find.text('Murah'), findsOneWidget);
    expect(find.text('Mahal'), findsOneWidget);

    // Filter kategori Murah: hanya item Bekasi yang tampil.
    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Filter riwayat'), findsOneWidget);

    await tester.tap(find.widgetWithText(ChoiceChip, 'Murah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();

    expect(find.text('Filter (1)'), findsOneWidget);
    expect(find.text('1 dari 2 estimasi'), findsOneWidget);
    expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);
    expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNothing);
    expect(find.text('September 2025'), findsNothing);
    expect(find.text('Agustus 2025'), findsOneWidget);

    // Atur ulang mengembalikan semua riwayat.
    await tester.tap(find.text('Filter (1)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Atur ulang'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();

    expect(find.text('Filter'), findsOneWidget);
    expect(find.text('2 dari 2 estimasi'), findsOneWidget);
    expect(find.text('September 2025'), findsOneWidget);
    expect(find.text('Agustus 2025'), findsOneWidget);
  });

  testWidgets(
    'ProfileScreen menampilkan kartu profil ke informasi pribadi, grup Bantuan & Ketentuan langsung, pengaturan di AppBar, serta tombol keluar',
    (tester) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            authRepositoryProvider.overrideWithValue(
              FakeAuthRepository.masuk(
                nama: 'Budi Santoso',
                email: 'budi@rumahpoint.id',
              ),
            ),
            userRepositoryProvider.overrideWithValue(_FakeUserRepository()),
          ],
          child: const MaterialApp(home: ProfileScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('budi@rumahpoint.id'), findsOneWidget);

      // Item grup Akun, menu Panduan aplikasi, dan folder perantara lama sudah dihapus.
      expect(find.text('Akun'), findsNothing);
      expect(find.text('Informasi pribadi'), findsNothing);
      expect(find.text('Preferensi wilayah'), findsNothing);
      expect(find.text('Pengaturan aplikasi'), findsNothing);
      expect(find.text('Panduan aplikasi'), findsNothing);
      expect(find.text('Bantuan dan ketentuan'), findsNothing);

      // Tombol pengaturan di AppBar, grup Bantuan & Ketentuan, serta tombol keluar tersedia.
      expect(find.byTooltip('Pengaturan aplikasi'), findsOneWidget);
      expect(find.text('Bantuan'), findsOneWidget);
      expect(find.text('Pertanyaan umum'), findsOneWidget);
      expect(find.text('Tentang dan kontak'), findsOneWidget);
      expect(find.text('Ketentuan', skipOffstage: false), findsOneWidget);
      expect(
        find.text('Syarat dan ketentuan', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Kebijakan privasi', skipOffstage: false),
        findsOneWidget,
      );
      expect(
        find.text('Disclaimer estimasi', skipOffstage: false),
        findsOneWidget,
      );

      final scrollable = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(
        find.text('Keluar dari akun'),
        200,
        scrollable: scrollable,
      );
      expect(find.text('Keluar dari akun'), findsOneWidget);

      // Kembali ke atas untuk mengetuk kartu profil.
      await tester.scrollUntilVisible(
        find.text('Budi Santoso'),
        -200,
        scrollable: scrollable,
      );

      // Seluruh kartu profil membuka informasi pribadi, termasuk nama dan email.
      await tester.tap(find.text('Budi Santoso'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonalInfoScreen), findsOneWidget);
      expect(find.text('Nama'), findsOneWidget);
      expect(find.text('Budi Santoso'), findsOneWidget);
      expect(find.text('Email'), findsOneWidget);
      expect(find.text('budi@rumahpoint.id'), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      await tester.tap(find.text('budi@rumahpoint.id'));
      await tester.pumpAndSettle();
      expect(find.byType(PersonalInfoScreen), findsOneWidget);

      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.byType(ProfileScreen), findsOneWidget);

      // Menu Bantuan & Ketentuan langsung membuka masing-masing halaman tujuan.
      Future<void> bukaDanKembali(String label, Type screenType) async {
        await tester.scrollUntilVisible(
          find.text(label),
          200,
          scrollable: scrollable,
        );
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        expect(find.byType(screenType), findsOneWidget);

        await tester.pageBack();
        await tester.pumpAndSettle();
        expect(find.byType(ProfileScreen), findsOneWidget);
      }

      await bukaDanKembali('Pertanyaan umum', FaqScreen);
      await bukaDanKembali('Tentang dan kontak', ContactUsScreen);
      await bukaDanKembali('Syarat dan ketentuan', TermsScreen);
      await bukaDanKembali('Kebijakan privasi', PrivacyScreen);
      await bukaDanKembali('Disclaimer estimasi', DisclaimerScreen);

      // Ikon roda gigi di AppBar membuka SettingsScreen.
      await tester.tap(find.byTooltip('Pengaturan aplikasi'));
      await tester.pumpAndSettle();
      expect(find.byType(SettingsScreen), findsOneWidget);
    },
  );

  testWidgets(
    'SettingsScreen dapat mengubah gpsPriorityProvider dan tidak menampilkan Wilayah default',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(container.read(gpsPriorityProvider), isFalse);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: SettingsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Wilayah default'), findsNothing);

      final gpsToggle = find.byType(Switch);
      expect(gpsToggle, findsOneWidget);

      await tester.tap(gpsToggle);
      await tester.pumpAndSettle();

      expect(container.read(gpsPriorityProvider), isTrue);
    },
  );
}

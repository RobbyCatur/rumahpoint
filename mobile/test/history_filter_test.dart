import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/features/prediction/domain/entities/prediction.dart';
import 'package:rumahpoint/features/prediction/domain/repositories/prediction_repository.dart';
import 'package:rumahpoint/features/prediction/domain/usecases/get_prediction_history.dart';
import 'package:rumahpoint/features/prediction/presentation/controllers/prediction_controller.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/prediction/presentation/widgets/history_filter_dialog.dart';
import 'package:rumahpoint/screens/history_screen.dart';
import 'package:rumahpoint/theme.dart';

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

class _FakeController extends PredictionController {
  _FakeController(PredictionState seed)
    : super(_FakeRepository(), GetPredictionHistory(_FakeRepository())) {
    state = seed;
  }
}

Prediction _prediction({
  required DateTime createdAt,
  String kategori = 'Mahal',
  String lokasi = 'Jakarta Selatan',
  String provinsi = 'DKI Jakarta',
}) {
  return Prediction(
    luasM2: 120,
    luasBangunan: 98,
    jumlahKamar: 3,
    jumlahKamarMandi: 2,
    usiaBangunan: 10,
    kondisi: 'Bekas',
    lokasi: lokasi,
    provinsi: provinsi,
    lokasiDidukung: true,
    estimasiHarga: 1520000000,
    estimasiString: 'Rp 1,52 Miliar',
    rentangBawah: 'Rp 1,14 Miliar',
    rentangAtas: 'Rp 1,90 Miliar',
    kategori: kategori,
    confidence: 0.952,
    createdAt: createdAt,
  );
}

Widget _wrap(List<Prediction> history, {ThemeData? theme}) {
  return ProviderScope(
    overrides: [
      predictionControllerProvider.overrideWith(
        (ref) => _FakeController(
          PredictionState(current: history.first, history: history),
        ),
      ),
    ],
    child: MaterialApp(theme: theme, home: const HistoryScreen()),
  );
}

class _RecordingNavigatorObserver extends NavigatorObserver {
  int pushCount = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushCount++;
  }
}

void main() {
  group('HistoryFilter.matches', () {
    final p = _prediction(createdAt: DateTime(2025, 9, 12));

    test('menyaring jenis perhitungan', () {
      expect(const HistoryFilter(sumber: 'prediksi').matches(p), isTrue);
      expect(const HistoryFilter(sumber: 'budget').matches(p), isFalse);
    });

    test('menyaring kategori', () {
      expect(const HistoryFilter(kategori: 'Mahal').matches(p), isTrue);
      expect(const HistoryFilter(kategori: 'Murah').matches(p), isFalse);
    });

    test('menyaring lokasi memakai label lengkap', () {
      expect(
        const HistoryFilter(lokasi: 'Jakarta Selatan, DKI Jakarta').matches(p),
        isTrue,
      );
      expect(
        const HistoryFilter(lokasi: 'Bekasi, Jawa Barat').matches(p),
        isFalse,
      );
    });

    test('rentang tanggal inklusif di kedua ujung', () {
      final range = DateTimeRange(
        start: DateTime(2025, 9, 12),
        end: DateTime(2025, 9, 12),
      );
      expect(HistoryFilter(tanggal: range).matches(p), isTrue);

      final outside = DateTimeRange(
        start: DateTime(2025, 8, 1),
        end: DateTime(2025, 8, 31),
      );
      expect(HistoryFilter(tanggal: outside).matches(p), isFalse);
    });

    test('pencarian mencakup lokasi dan provinsi', () {
      expect(const HistoryFilter().matchesQuery(p, 'jakarta'), isTrue);
      expect(const HistoryFilter().matchesQuery(p, 'dki'), isTrue);
      expect(const HistoryFilter().matchesQuery(p, 'bandung'), isFalse);
      expect(const HistoryFilter().matchesQuery(p, '  '), isTrue);
    });

    test('timestamp UTC (Z) dibandingkan memakai tanggal lokal', () {
      // Gunakan waktu UTC yang melintasi batas hari lokal pada zona waktu
      // non-UTC (mis. +07:00 atau -05:00) dan tetap valid saat runner UTC.
      final offset = DateTime(2025, 9, 12).timeZoneOffset;
      final utc = offset.isNegative
          ? DateTime.parse('2025-09-13T00:30:00Z')
          : DateTime.parse('2025-09-12T23:30:00Z');
      final local = utc.toLocal();
      final localDay = DateTime(local.year, local.month, local.day);
      final utcDay = DateTime(utc.year, utc.month, utc.day);
      final prevDay = DateTime(localDay.year, localDay.month, localDay.day - 1);
      final nextDay = DateTime(localDay.year, localDay.month, localDay.day + 1);

      final item = _prediction(createdAt: utc);
      expect(
        HistoryFilter(
          tanggal: DateTimeRange(start: localDay, end: localDay),
        ).matches(item),
        isTrue,
      );
      expect(
        HistoryFilter(
          tanggal: DateTimeRange(start: prevDay, end: prevDay),
        ).matches(item),
        isFalse,
      );
      expect(
        HistoryFilter(
          tanggal: DateTimeRange(start: nextDay, end: nextDay),
        ).matches(item),
        isFalse,
      );
      if (localDay != utcDay) {
        expect(
          HistoryFilter(
            tanggal: DateTimeRange(start: utcDay, end: utcDay),
          ).matches(item),
          isFalse,
        );
      }
    });
  });

  testWidgets('Filter tanpa hasil menampilkan pesan dan bisa direset', (
    tester,
  ) async {
    final mahal = _prediction(createdAt: DateTime(2025, 9, 12));
    await tester.pumpWidget(_wrap([mahal]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ChoiceChip, 'Murah'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Terapkan'));
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada yang cocok'), findsOneWidget);
    expect(
      find.text(
        'Tidak ada riwayat yang sesuai dengan pencarian atau filter aktif.',
      ),
      findsOneWidget,
    );
    expect(find.text('0 dari 1 estimasi'), findsOneWidget);
    expect(find.text('Filter (1)'), findsOneWidget);
    expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNothing);

    await tester.tap(find.text('Atur ulang filter'));
    await tester.pumpAndSettle();

    expect(find.text('Tidak ada yang cocok'), findsNothing);
    expect(find.text('Jakarta Selatan, DKI Jakarta'), findsOneWidget);
    expect(find.text('1 dari 1 estimasi'), findsOneWidget);
    expect(find.text('Filter'), findsOneWidget);
  });

  testWidgets('Filter membuka pemilih rentang tanggal', (tester) async {
    final mahal = _prediction(createdAt: DateTime(2025, 9, 12));
    await tester.pumpWidget(_wrap([mahal]));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Filter'));
    await tester.pumpAndSettle();
    expect(find.text('Semua tanggal'), findsOneWidget);

    await tester.tap(find.text('Semua tanggal'));
    await tester.pumpAndSettle();
    expect(find.text('Pilih rentang tanggal'), findsOneWidget);

    await tester.tap(find.byType(CloseButton));
    await tester.pumpAndSettle();
    expect(find.text('Filter riwayat'), findsOneWidget);
    expect(find.text('Semua tanggal'), findsOneWidget);
  });

  for (final entry in <({String label, ThemeData theme})>[
    (label: 'Light Mode', theme: buildAppTheme()),
    (label: 'Dark Mode', theme: buildDarkTheme()),
  ]) {
    testWidgets(
      'Sheet filter merender tanpa crash/overflow di ${entry.label} (360x640, 1.25x)',
      (tester) async {
        tester.view.physicalSize = const Size(360, 640);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.reset);

        final items = [
          _prediction(
            createdAt: DateTime(2025, 8, 3),
            kategori: 'Murah',
            lokasi: 'Bekasi',
            provinsi: 'Jawa Barat',
          ),
          _prediction(
            createdAt: DateTime(2025, 9, 10),
            kategori: 'Murah',
            lokasi: 'Jakarta Selatan',
            provinsi: 'DKI Jakarta',
          ),
          _prediction(
            createdAt: DateTime(2025, 9, 12),
            kategori: 'Mahal',
            lokasi: 'Jakarta Selatan',
            provinsi: 'DKI Jakarta',
          ),
        ];

        var filter = const HistoryFilter();

        await tester.pumpWidget(
          MaterialApp(
            theme: entry.theme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(1.25)),
              child: child!,
            ),
            home: StatefulBuilder(
              builder: (context, setState) {
                final filtered = items.where(filter.matches).toList();
                return Scaffold(
                  body: SafeArea(
                    child: Column(
                      children: [
                        TextButton(
                          onPressed: () async {
                            final next = await showHistoryFilterDialog(
                              context,
                              initial: filter,
                              locations: const [
                                'Bekasi, Jawa Barat',
                                'Jakarta Selatan, DKI Jakarta',
                              ],
                            );
                            if (next != null) setState(() => filter = next);
                          },
                          child: const Text('Filter'),
                        ),
                        Expanded(
                          child: ListView(
                            children: [
                              for (final p in filtered)
                                ListTile(
                                  title: Text(predictionLocationLabel(p)),
                                  subtitle: Text(p.kategori),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Filter'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Filter riwayat'), findsOneWidget);

        await tester.tap(find.widgetWithText(ChoiceChip, 'Murah'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bekasi, Jawa Barat').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);
        expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNothing);

        await tester.tap(find.text('Filter'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Atur ulang'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);
        expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNWidgets(2));
      },
    );

    testWidgets(
      'HistoryScreen memfilter kategori & lokasi lalu mereset dengan ${entry.label}',
      (tester) async {
        final bekasiMurah = _prediction(
          createdAt: DateTime(2025, 8, 3),
          kategori: 'Murah',
          lokasi: 'Bekasi',
          provinsi: 'Jawa Barat',
        );
        final jakartaMurah = _prediction(
          createdAt: DateTime(2025, 9, 10),
          kategori: 'Murah',
          lokasi: 'Jakarta Selatan',
          provinsi: 'DKI Jakarta',
        );
        final jakartaMahal = _prediction(
          createdAt: DateTime(2025, 9, 12),
          kategori: 'Mahal',
          lokasi: 'Jakarta Selatan',
          provinsi: 'DKI Jakarta',
        );

        await tester.pumpWidget(
          _wrap([bekasiMurah, jakartaMurah, jakartaMahal], theme: entry.theme),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Filter'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.text('Filter riwayat'), findsOneWidget);

        await tester.tap(find.widgetWithText(ChoiceChip, 'Murah'));
        await tester.pumpAndSettle();

        await tester.tap(find.byType(DropdownButton<String>));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Bekasi, Jawa Barat').last);
        await tester.pumpAndSettle();

        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Filter (2)'), findsOneWidget);
        expect(find.text('1 dari 3 estimasi'), findsOneWidget);
        expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);
        expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNothing);

        await tester.tap(find.text('Filter (2)'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        await tester.tap(find.text('Atur ulang'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Terapkan'));
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        expect(find.text('Filter'), findsOneWidget);
        expect(find.text('3 dari 3 estimasi'), findsOneWidget);
        expect(find.text('Bekasi, Jawa Barat'), findsOneWidget);
        expect(find.text('Jakarta Selatan, DKI Jakarta'), findsNWidgets(2));
      },
    );
  }

  testWidgets(
    'showHistoryFilterDialog memakai root navigator di atas NavigationBar',
    (tester) async {
      final rootObserver = _RecordingNavigatorObserver();
      final nestedObserver = _RecordingNavigatorObserver();
      late BuildContext nestedContext;
      HistoryFilter? applied;

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          navigatorObservers: [rootObserver],
          home: Scaffold(
            body: Navigator(
              observers: [nestedObserver],
              onGenerateRoute: (_) => MaterialPageRoute<void>(
                builder: (context) {
                  nestedContext = context;
                  return Center(
                    child: ElevatedButton(
                      onPressed: () async {
                        applied = await showHistoryFilterDialog(
                          nestedContext,
                          initial: const HistoryFilter(),
                          locations: const ['Jakarta Selatan, DKI Jakarta'],
                        );
                      },
                      child: const Text('Buka filter'),
                    ),
                  );
                },
              ),
            ),
            bottomNavigationBar: NavigationBar(
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Beranda',
                ),
                NavigationDestination(
                  icon: Icon(Icons.receipt_long_outlined),
                  label: 'Riwayat',
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      final rootPushesBefore = rootObserver.pushCount;
      final nestedPushesBefore = nestedObserver.pushCount;

      await tester.tap(find.text('Buka filter'));
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Filter riwayat'), findsOneWidget);
      expect(rootObserver.pushCount, rootPushesBefore + 1);
      expect(nestedObserver.pushCount, nestedPushesBefore);

      // Pastikan sheet dirender di atas root overlay sehingga menutup area bawah.
      final applyRect = tester.getRect(find.text('Terapkan'));
      final navBarRect = tester.getRect(find.byType(NavigationBar));
      expect(applyRect.bottom, greaterThanOrEqualTo(navBarRect.top));

      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();
      expect(find.text('Filter riwayat'), findsNothing);
      expect(applied, isNull);
      expect(tester.takeException(), isNull);

      // Buka lagi dan terapkan untuk memastikan nilai balik juga berjalan bersih.
      await tester.tap(find.text('Buka filter'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ChoiceChip, 'Mahal'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Terapkan'));
      await tester.pumpAndSettle();

      expect(find.text('Filter riwayat'), findsNothing);
      expect(applied?.kategori, 'Mahal');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Lokasi kosong atau spasi saja tidak memicu error duplikat DropdownMenuItem',
    (tester) async {
      final kosong = _prediction(
        createdAt: DateTime(2025, 9, 10),
        lokasi: '',
        provinsi: '',
      );
      final spasi = _prediction(
        createdAt: DateTime(2025, 9, 11),
        lokasi: '   ',
        provinsi: '',
      );
      final valid = _prediction(
        createdAt: DateTime(2025, 9, 12),
        lokasi: 'Jakarta Selatan',
        provinsi: 'DKI Jakarta',
      );

      await tester.pumpWidget(
        _wrap([kosong, spasi, valid], theme: buildAppTheme()),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Filter'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final dropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(dropdown.value, '');
      expect(dropdown.items?.map((item) => item.value).toList(), [
        '',
        'Jakarta Selatan, DKI Jakarta',
      ]);

      // Lokasi awal yang tidak ada dalam daftar jatuh aman ke '' (Semua lokasi).
      await tester.tap(find.byTooltip('Tutup'));
      await tester.pumpAndSettle();

      await tester.pumpWidget(
        MaterialApp(
          theme: buildAppTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () {
                  showHistoryFilterDialog(
                    context,
                    initial: const HistoryFilter(lokasi: 'Kota Hilang'),
                    locations: const ['', '   ', 'Jakarta Selatan, DKI Jakarta'],
                  );
                },
                child: const Text('Buka lagi'),
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('Buka lagi'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final fallbackDropdown = tester.widget<DropdownButton<String>>(
        find.byType(DropdownButton<String>),
      );
      expect(fallbackDropdown.value, '');
    },
  );

  testWidgets('Kartu riwayat menandai entri yang berasal dari budget', (
    tester,
  ) async {
    final dariBudget = Prediction(
      luasM2: 100,
      luasBangunan: 80,
      jumlahKamar: 5,
      jumlahKamarMandi: 3,
      usiaBangunan: 0,
      kondisi: 'Baru',
      lokasi: 'Bekasi',
      provinsi: 'Jawa Barat',
      lokasiDidukung: true,
      estimasiHarga: 1081900000,
      estimasiString: 'Rp 1,08 Miliar',
      rentangBawah: '',
      rentangAtas: '',
      kategori: 'Mahal',
      confidence: 0.81,
      createdAt: DateTime(2026, 12, 13, 9),
      sumber: 'budget',
      budget: 500000000,
    );

    await tester.pumpWidget(_wrap([dariBudget]));
    await tester.pumpAndSettle();

    expect(find.textContaining('Dari budget Rp 500 jt'), findsOneWidget);
    expect(find.byIcon(Icons.payments_outlined), findsOneWidget);
  });
}

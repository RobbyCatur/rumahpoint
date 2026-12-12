import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/prediction/domain/entities/wilayah.dart';
import 'package:rumahpoint/features/prediction/presentation/widgets/wilayah_field.dart';
import 'package:rumahpoint/theme.dart';

class _WilayahFieldHarness extends StatefulWidget {
  const _WilayahFieldHarness({this.initial, this.onSelected});

  final KabupatenKota? initial;
  final ValueChanged<KabupatenKota>? onSelected;

  @override
  State<_WilayahFieldHarness> createState() => _WilayahFieldHarnessState();
}

class _WilayahFieldHarnessState extends State<_WilayahFieldHarness> {
  late KabupatenKota? _selected = widget.initial;

  @override
  Widget build(BuildContext context) {
    return WilayahField(
      value: _selected,
      onChanged: (value) {
        setState(() => _selected = value);
        widget.onSelected?.call(value);
      },
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void useCompactSurface(WidgetTester tester) {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
  }

  Future<void> pumpPickerField(
    WidgetTester tester, {
    required ThemeData theme,
    required double textScale,
    KabupatenKota? initial,
    ValueChanged<KabupatenKota>? onSelected,
  }) async {
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: theme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(textScale)),
            child: child!,
          ),
          home: Scaffold(
            body: Padding(
              padding: const EdgeInsets.all(16),
              child: _WilayahFieldHarness(
                initial: initial,
                onSelected: onSelected,
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> bukaPicker(WidgetTester tester, {String? label}) async {
    await tester.tap(find.text(label ?? 'Pilih kabupaten/kota'));
    await tester.pumpAndSettle();
    expect(find.byType(WilayahPickerSheet), findsOneWidget);
  }

  Finder pickerScrollable() => find.descendant(
    of: find.byType(ListView),
    matching: find.byType(Scrollable),
  );

  final temaUji = <(String, ThemeData)>[
    ('Light Mode', buildAppTheme()),
    ('Dark Mode', buildDarkTheme()),
  ];
  const skalaTeks = <double>[1.10, 1.25, 1.4];

  for (final (namaTema, tema) in temaUji) {
    for (final skala in skalaTeks) {
      testWidgets(
        'Step 1 provinsi bebas overflow pada $namaTema dengan textScaler $skala',
        (tester) async {
          useCompactSurface(tester);
          await pumpPickerField(tester, theme: tema, textScale: skala);
          await bukaPicker(tester);

          expect(find.text('Pilih provinsi'), findsOneWidget);
          expect(find.text('Aceh'), findsOneWidget);
          expect(find.byType(ListTile), findsWidgets);
          expect(tester.takeException(), isNull);

          // Gulir melewati provinsi bernamakan panjang hingga item terakhir.
          await tester.scrollUntilVisible(
            find.text('Kepulauan Bangka Belitung'),
            160,
            scrollable: pickerScrollable(),
          );
          await tester.pumpAndSettle();
          expect(find.text('Kepulauan Bangka Belitung'), findsOneWidget);
          expect(tester.takeException(), isNull);

          await tester.scrollUntilVisible(
            find.text('Sumatera Utara'),
            160,
            scrollable: pickerScrollable(),
          );
          await tester.pumpAndSettle();
          expect(find.text('Sumatera Utara'), findsOneWidget);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }

  testWidgets(
    'Step 2 kab/kota nama terpanjang tampil utuh tanpa overflow dan dapat dipilih',
    (tester) async {
      useCompactSurface(tester);
      KabupatenKota? terpilih;
      await pumpPickerField(
        tester,
        theme: buildAppTheme(),
        textScale: 1.25,
        onSelected: (value) => terpilih = value,
      );
      await bukaPicker(tester);

      await tester.scrollUntilVisible(
        find.text('Sumatera Selatan'),
        160,
        scrollable: pickerScrollable(),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text('Sumatera Selatan'));
      await tester.pumpAndSettle();
      expect(find.text('Sumatera Selatan'), findsOneWidget);
      expect(find.text('Cari kabupaten/kota'), findsOneWidget);
      expect(tester.takeException(), isNull);

      const namaTerpanjang = 'Kabupaten Penukal Abab Lematang Ilir';
      await tester.scrollUntilVisible(
        find.text(namaTerpanjang),
        140,
        scrollable: pickerScrollable(),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      final target = find.text(namaTerpanjang);
      expect(target, findsOneWidget);
      final sheetBox = tester.getRect(find.byType(WilayahPickerSheet));
      final tileBox = tester.getRect(
        find.ancestor(of: target, matching: find.byType(ListTile)),
      );
      expect(tileBox.height, greaterThan(0));
      expect(tileBox.top, greaterThanOrEqualTo(sheetBox.top));
      expect(tileBox.bottom, lessThanOrEqualTo(sheetBox.bottom));

      await tester.tap(target);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(WilayahPickerSheet), findsNothing);
      expect(terpilih?.nama, namaTerpanjang);
      expect(terpilih?.provinsi, 'Sumatera Selatan');
      expect(find.text('$namaTerpanjang, Sumatera Selatan'), findsOneWidget);
    },
  );

  testWidgets(
    'Pencarian di step 1 & step 2 menyaring wilayah dan tombol kembali bekerja',
    (tester) async {
      useCompactSurface(tester);
      await pumpPickerField(tester, theme: buildAppTheme(), textScale: 1.10);
      await bukaPicker(tester);

      // Pencarian di step 1 (provinsi).
      final searchField = find.byType(TextField);
      await tester.enterText(searchField, 'jawa');
      await tester.pumpAndSettle();
      expect(find.text('Jawa Barat'), findsOneWidget);
      expect(find.text('Jawa Tengah'), findsOneWidget);
      expect(find.text('Jawa Timur'), findsOneWidget);
      expect(find.text('Aceh'), findsNothing);

      // Query kosong di step 1 menampilkan pesan kosong.
      await tester.enterText(searchField, 'wilayah-tidak-ada');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada wilayah yang cocok'), findsOneWidget);

      // Pilih provinsi hasil pencarian.
      await tester.enterText(searchField, 'sumatera selatan');
      await tester.pumpAndSettle();
      expect(find.text('Sumatera Selatan'), findsOneWidget);
      await tester.tap(find.text('Sumatera Selatan'));
      await tester.pumpAndSettle();

      // Masuk ke step 2 dengan pencarian ter-reset.
      expect(find.text('Cari kabupaten/kota'), findsOneWidget);
      expect(find.byTooltip('Kembali ke daftar provinsi'), findsOneWidget);

      // Pencarian di step 2 (kab/kota).
      await tester.enterText(searchField, 'penukal');
      await tester.pumpAndSettle();
      expect(find.text('Kabupaten Penukal Abab Lematang Ilir'), findsOneWidget);
      expect(find.text('Palembang'), findsNothing);

      // Query kosong di step 2 menampilkan pesan kosong.
      await tester.enterText(searchField, 'kota-tidak-ada');
      await tester.pumpAndSettle();
      expect(find.text('Tidak ada wilayah yang cocok'), findsOneWidget);

      // Tombol kembali membawa user ke step 1 dan mereset filter.
      await tester.tap(find.byTooltip('Kembali ke daftar provinsi'));
      await tester.pumpAndSettle();
      expect(find.text('Pilih provinsi'), findsOneWidget);
      expect(find.text('Cari provinsi'), findsOneWidget);
      expect(find.byTooltip('Kembali ke daftar provinsi'), findsNothing);
      expect(find.text('Aceh'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}

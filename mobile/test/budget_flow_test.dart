import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/core/format.dart';
import 'package:rumahpoint/features/budget/domain/entities/budget_result.dart';
import 'package:rumahpoint/features/budget/domain/repositories/budget_repository.dart';
import 'package:rumahpoint/features/budget/presentation/providers/budget_providers.dart';
import 'package:rumahpoint/features/budget/presentation/screens/budget_form_screen.dart';
import 'package:rumahpoint/features/budget/presentation/screens/budget_result_screen.dart';

import 'support/auth_fakes.dart';

class _FakeBudgetRepository implements BudgetRepository {
  BudgetResult result = _result();
  Failure? failure;
  int calls = 0;
  Map<String, Object?>? lastRequest;

  @override
  Future<({BudgetResult? result, Failure? failure})> recommend({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  }) async {
    calls++;
    lastRequest = {
      'budget': budget,
      'lokasi': lokasi,
      'luas_m2': luasM2,
      'luas_bangunan': luasBangunan,
      'jumlah_kamar': jumlahKamar,
      'jumlah_kamar_mandi': jumlahKamarMandi,
      'usia_bangunan': usiaBangunan,
    };
    return (result: failure == null ? result : null, failure: failure);
  }
}

BudgetPrediction _prediction(int harga, {String? label}) {
  const budget = 500000000;
  final selisih = harga - budget;
  return BudgetPrediction(
    estimasiHarga: harga,
    estimasiString: '',
    kategori: harga > budget ? 'Mahal' : 'Murah',
    confidence: 0.85,
    selisih: selisih,
    selisihPersen: selisih / budget * 100,
    selisihString: selisih == 0
        ? 'Sesuai budget'
        : selisih > 0
        ? 'Budget kurang ${formatRupiah(selisih)}'
        : 'Budget lebih ${formatRupiah(-selisih)}',
    posisi: selisih == 0
        ? 'sesuai'
        : selisih > 0
        ? 'di_atas'
        : 'di_bawah',
    spesifikasi: const BudgetSpecification(
      luasM2: 100.5,
      luasBangunan: 80,
      jumlahKamar: 5,
      jumlahKamarMandi: 3,
      usiaBangunan: 9,
    ),
    label: label,
  );
}

BudgetResult _result({bool exact = false, int options = 3}) {
  return BudgetResult(
    mode: exact ? 'tepat' : 'rekomendasi',
    budget: 500000000,
    budgetString: '',
    lokasi: 'Bekasi',
    provinsi: 'Jawa Barat',
    cukupData: true,
    profil: const BudgetProfile(n: 0),
    prediksi: exact ? _prediction(1000000000) : null,
    opsi: exact
        ? const []
        : [
            _prediction(450000000, label: 'Di bawah budget'),
            if (options > 1) _prediction(500000000, label: 'Sesuai budget'),
            if (options > 2) _prediction(550000000, label: 'Di atas budget'),
          ],
  );
}

Finder _budgetField() => find.ancestor(
  of: find.byWidgetPredicate(
    (widget) => widget is TextField && widget.decoration?.prefixText == 'Rp ',
  ),
  matching: find.byType(TextFormField),
);

Finder _detailField(String label) {
  final column = find
      .ancestor(of: find.text(label), matching: find.byType(Column))
      .first;
  return find.descendant(of: column, matching: find.byType(TextFormField));
}

Future<void> _tapVisible(WidgetTester tester, Finder target) async {
  await tester.scrollUntilVisible(
    target,
    300,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Future<void> _openBudget(
  WidgetTester tester,
  _FakeBudgetRepository repository, {
  bool savedLocation = true,
  bool smallDark = false,
}) async {
  tester.view.physicalSize = smallDark
      ? const Size(320, 900)
      : const Size(900, 1900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  if (smallDark) {
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  }
  SharedPreferences.setMockInitialValues({
    'rp_tutorial_v1_beranda': true,
    'rp_tutorial_v1_riwayat': true,
    'rp_tutorial_v1_profil': true,
    if (smallDark) 'rp_theme_mode_v2': 'dark',
    if (savedLocation)
      'rp_preferensi_wilayah': jsonEncode({
        'nama': 'Bekasi',
        'provinsi': 'Jawa Barat',
      }),
  });
  await pumpAplikasi(
    tester,
    auth: FakeAuthRepository.masuk(),
    overrides: [budgetRepositoryProvider.overrideWithValue(repository)],
  );
  await _tapVisible(tester, find.text('Cari properti dari budgetmu'));
  expect(find.byType(BudgetFormScreen), findsOneWidget);
}

Future<void> _setBudget(WidgetTester tester) async {
  await tester.scrollUntilVisible(
    _budgetField(),
    200,
    scrollable: find
        .descendant(
          of: find.byType(ListView).last,
          matching: find.byType(Scrollable),
        )
        .first,
  );
  await tester.enterText(_budgetField(), '500000000');
  await tester.pumpAndSettle();
}

Future<void> _submit(WidgetTester tester) =>
    _tapVisible(tester, find.text('Cari rekomendasi'));

void main() {
  testWidgets('Budget dan lokasi wajib sebelum meminta rekomendasi', (
    tester,
  ) async {
    final repository = _FakeBudgetRepository();
    await _openBudget(tester, repository, savedLocation: false);

    await _submit(tester);
    expect(find.text('Isi budget lebih dari nol.'), findsOneWidget);
    expect(repository.calls, 0);

    await _setBudget(tester);
    await _submit(tester);
    expect(find.text('Pilih lokasi yang ingin dicari.'), findsOneWidget);
    expect(repository.calls, 0);

    await _tapVisible(tester, find.text('Pilih kabupaten/kota'));
    await tester.enterText(
      find.widgetWithText(TextField, 'Cari provinsi'),
      'Jawa Barat',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Jawa Barat').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Cari kabupaten/kota'),
      'Bekasi',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Bekasi'));
    await tester.pumpAndSettle();
    await _submit(tester);

    expect(repository.calls, 1);
    expect(repository.lastRequest!['budget'], 500000000);
    expect(repository.lastRequest!['lokasi'], 'Bekasi');
    expect(repository.lastRequest!['luas_m2'], isNull);
    expect(repository.lastRequest!['jumlah_kamar'], isNull);
    expect(find.byType(BudgetResultScreen), findsOneWidget);
  });

  testWidgets('Detail tidak valid ditolak dan detail valid diteruskan utuh', (
    tester,
  ) async {
    final repository = _FakeBudgetRepository()..result = _result(exact: true);
    await _openBudget(tester, repository);
    await _setBudget(tester);
    await _tapVisible(tester, find.text('Punya detail properti?'));

    await tester.enterText(_detailField('Luas tanah'), '100,,5');
    await _submit(tester);
    expect(repository.calls, 0);
    expect(find.text('Isi angka lebih dari nol.'), findsOneWidget);

    await tester.enterText(_detailField('Luas tanah'), '100,5');
    await tester.enterText(_detailField('Kamar tidur'), '0');
    await _submit(tester);
    expect(repository.calls, 0);
    expect(find.text('Isi angka lebih dari nol.'), findsOneWidget);

    await tester.enterText(_detailField('Kamar tidur'), '5');
    await tester.enterText(_detailField('Kamar mandi'), '3');
    // Detail tetap harus ikut meskipun panel ditutup sebelum mengirim.
    await _tapVisible(tester, find.text('Punya detail properti?'));
    await _submit(tester);

    expect(repository.calls, 1);
    expect(repository.lastRequest!['luas_m2'], 100.5);
    expect(repository.lastRequest!['luas_bangunan'], isNull);
    expect(repository.lastRequest!['jumlah_kamar'], 5);
    expect(repository.lastRequest!['jumlah_kamar_mandi'], 3);
    expect(find.text('Perkiraan harga'), findsOneWidget);
    expect(find.text('Rp 1.000.000.000'), findsOneWidget);
    expect(find.textContaining('Budget kurang Rp 500.000.000'), findsOneWidget);
    expect(find.textContaining('100,0%'), findsOneWidget);
    expect(find.text('100,5 m²'), findsOneWidget);
    expect(find.text('3 pilihan di sekitar budget'), findsNothing);
  });

  testWidgets('Kegagalan dapat dicoba ulang dan hasil menampilkan selisih', (
    tester,
  ) async {
    final repository = _FakeBudgetRepository()
      ..failure = const NetworkFailure('Layanan sedang sibuk. Coba lagi.');
    await _openBudget(tester, repository);
    await _setBudget(tester);
    await _submit(tester);

    expect(repository.calls, 1);
    expect(find.byType(BudgetFormScreen), findsOneWidget);
    expect(find.text('Layanan sedang sibuk. Coba lagi.'), findsWidgets);

    repository.failure = null;
    await _submit(tester);
    expect(repository.calls, 2);
    expect(find.text('3 pilihan'), findsOneWidget);
    expect(find.text('3 pilihan di sekitar budget'), findsOneWidget);
    expect(find.text('Rp 450.000.000'), findsOneWidget);
    expect(find.text('Rp 550.000.000'), findsOneWidget);
    expect(find.textContaining('Budget lebih Rp 50.000.000'), findsOneWidget);
    expect(find.textContaining('Budget kurang Rp 50.000.000'), findsOneWidget);
    expect(find.text('Perkiraan harga'), findsNothing);
  });

  testWidgets('Satu kandidat menampilkan jumlah pilihan yang sebenarnya', (
    tester,
  ) async {
    final repository = _FakeBudgetRepository()..result = _result(options: 1);
    await _openBudget(tester, repository);
    await _setBudget(tester);
    await _submit(tester);

    expect(find.text('1 pilihan'), findsOneWidget);
    expect(find.text('1 pilihan di sekitar budget'), findsOneWidget);
    expect(find.text('Variasi harga terbatas'), findsOneWidget);
    expect(find.text('3 pilihan'), findsNothing);
    expect(find.text('3 pilihan di sekitar budget'), findsNothing);
  });

  testWidgets('Form dan kedua hasil tetap terbaca di dark mode 320px skala 2', (
    tester,
  ) async {
    final previousError = FlutterError.onError;
    FlutterError.onError = (details) { FlutterError.dumpErrorToConsole(details, forceReport: true); previousError!(details); };
    addTearDown(() => FlutterError.onError = previousError);
    final repository = _FakeBudgetRepository();
    await _openBudget(tester, repository, smallDark: true);
    expect(
      Theme.of(tester.element(find.byType(BudgetFormScreen))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    await _setBudget(tester);
    await _tapVisible(tester, find.text('Punya detail properti?'));
    expect(tester.takeException(), isNull);
    await _submit(tester);
    expect(find.byType(BudgetResultScreen), findsOneWidget);
    await _tapVisible(tester, find.text('Ubah budget & lokasi'));
    expect(tester.takeException(), isNull);

    repository.result = _result(exact: true);
    // Detail masih terbuka pada form yang sama setelah hasil pertama.
    await tester.scrollUntilVisible(
      _detailField('Luas tanah'),
      -200,
      scrollable: find
          .descendant(
            of: find.byType(ListView).last,
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.enterText(_detailField('Luas tanah'), '100,5');
    await _submit(tester);
    await _tapVisible(tester, find.text('Ubah budget & lokasi'));
    expect(tester.takeException(), isNull);
  });
}

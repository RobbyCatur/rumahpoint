import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/features/prediction/data/services/result_share_service.dart';
import 'package:rumahpoint/features/prediction/domain/entities/prediction.dart';
import 'package:rumahpoint/features/prediction/domain/repositories/prediction_repository.dart';
import 'package:rumahpoint/features/prediction/domain/usecases/get_prediction_history.dart';
import 'package:rumahpoint/features/prediction/presentation/controllers/prediction_controller.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/share_providers.dart';
import 'package:rumahpoint/features/prediction/presentation/widgets/share_result_sheet.dart';
import 'package:rumahpoint/screens/history_screen.dart';
import 'package:rumahpoint/screens/result_screen.dart';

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
  }) async =>
      (prediction: null, failure: null);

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

/// Layanan bagikan palsu: tidak memanggil plugin `share_plus`/`gal`.
class _FakeShareService implements ResultShareService {
  int jumlahBagikan = 0;
  int jumlahSimpan = 0;

  /// Bila diisi, `tangkapGambar` melempar galat ini.
  Object? galatTangkap;

  @override
  double get pixelRatio => 3;

  @override
  Future<Uint8List> tangkapGambar(GlobalKey kunci) async {
    final galat = galatTangkap;
    if (galat != null) throw galat;
    return Uint8List.fromList(const [1, 2, 3]);
  }

  @override
  Future<HasilBagikan> bagikan(
    Uint8List bytes,
    Prediction prediction, {
    Rect? sharePositionOrigin,
  }) async {
    jumlahBagikan++;
    return HasilBagikan.dibagikan;
  }

  @override
  Future<HasilBagikan> simpanKeGaleri(
    Uint8List bytes,
    Prediction prediction,
  ) async {
    jumlahSimpan++;
    return HasilBagikan.disimpan;
  }
}

final _prediksi = Prediction(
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

Widget _wrap(Widget child, _FakeShareService layanan) {
  return ProviderScope(
    overrides: [
      predictionControllerProvider.overrideWith(
        (ref) => _FakeController(
          PredictionState(current: _prediksi, history: [_prediksi]),
        ),
      ),
      resultShareServiceProvider.overrideWithValue(layanan),
    ],
    child: MaterialApp(home: child),
  );
}

/// Buka pratinjau dari layar Hasil lewat ikon bagikan di AppBar.
Future<void> _bukaPratinjau(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Bagikan hasil').first);
  await tester.pumpAndSettle();
}

/// Setelah tombol aksi ditekan, beri waktu nyata agar `precacheImage` (dekode
/// logo) selesai, baru selesaikan sisa animasi.
Future<void> _selesaikanAksi(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 200)),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Hasil: tombol bagikan membuka pratinjau kartu', (tester) async {
    await tester.pumpWidget(_wrap(const ResultScreen(), _FakeShareService()));
    await tester.pumpAndSettle();

    await _bukaPratinjau(tester);

    expect(
      find.text('Pratinjau gambar yang akan dibagikan.'),
      findsOneWidget,
    );
    // Isi kartu yang ikut tertangkap sebagai gambar.
    expect(find.text('Estimasi Harga Properti'), findsOneWidget);
    expect(find.text('rumahpoint.soraven.web.id'), findsOneWidget);
    expect(find.text('Kondisi'), findsNothing);
    expect(find.text('Bekas'), findsNothing);
    expect(find.text('Simpan galeri'), findsOneWidget);
  });

  testWidgets('Hasil: simpan ke galeri memberi konfirmasi dan menutup pratinjau',
      (tester) async {
    final layanan = _FakeShareService();
    await tester.pumpWidget(_wrap(const ResultScreen(), layanan));
    await tester.pumpAndSettle();

    await _bukaPratinjau(tester);
    await tester.tap(find.text('Simpan galeri'));
    await _selesaikanAksi(tester);

    expect(layanan.jumlahSimpan, 1);
    expect(find.text('Gambar disimpan ke galeri.'), findsOneWidget);
    expect(find.text('Pratinjau gambar yang akan dibagikan.'), findsNothing);
  });

  testWidgets('Hasil: bagikan memanggil share sheet sistem sekali',
      (tester) async {
    final layanan = _FakeShareService();
    await tester.pumpWidget(_wrap(const ResultScreen(), layanan));
    await tester.pumpAndSettle();

    await _bukaPratinjau(tester);
    await tester.tap(find.text('Bagikan'));
    await _selesaikanAksi(tester);

    expect(layanan.jumlahBagikan, 1);
    expect(layanan.jumlahSimpan, 0);
    expect(find.text('Pratinjau gambar yang akan dibagikan.'), findsNothing);
  });

  testWidgets('Riwayat: ikon bagikan di kartu membuka pratinjau', (tester) async {
    await tester.pumpWidget(_wrap(const HistoryScreen(), _FakeShareService()));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Bagikan hasil'));
    await tester.pumpAndSettle();

    expect(
      find.text('Pratinjau gambar yang akan dibagikan.'),
      findsOneWidget,
    );
  });

  testWidgets('Gagal menangkap gambar: pesan galat tampil di pratinjau',
      (tester) async {
    final layanan = _FakeShareService()
      ..galatTangkap = const ShareException('Kartu hasil belum siap. Coba lagi.');
    await tester.pumpWidget(_wrap(const ResultScreen(), layanan));
    await tester.pumpAndSettle();

    await _bukaPratinjau(tester);
    await tester.tap(find.text('Bagikan'));
    await _selesaikanAksi(tester);

    expect(layanan.jumlahBagikan, 0);
    expect(find.text('Kartu hasil belum siap. Coba lagi.'), findsOneWidget);
  });

  testWidgets('Pratinjau tetap muat di layar sempit 320 px', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          resultShareServiceProvider.overrideWithValue(_FakeShareService()),
        ],
        child: MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () => showShareResultSheet(context, _prediksi),
                child: const Text('buka'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('buka'));
    await tester.pumpAndSettle();

    // Overflow kartu akan melempar error di test; cukup pastikan sheet tampil.
    expect(
      find.text('Pratinjau gambar yang akan dibagikan.'),
      findsOneWidget,
    );
    expect(find.text('Simpan galeri'), findsOneWidget);
  });
}

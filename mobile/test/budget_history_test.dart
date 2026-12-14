import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/core/account_scope.dart';
import 'package:rumahpoint/core/failures.dart';
import 'package:rumahpoint/core/format.dart';
import 'package:rumahpoint/features/budget/domain/budget_history.dart';
import 'package:rumahpoint/features/budget/domain/entities/budget_result.dart';
import 'package:rumahpoint/features/budget/domain/repositories/budget_repository.dart';
import 'package:rumahpoint/features/budget/presentation/providers/budget_providers.dart';
import 'package:rumahpoint/features/prediction/domain/entities/prediction.dart';
import 'package:rumahpoint/features/prediction/domain/repositories/prediction_repository.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';

BudgetSpecification _spek({
  double luasM2 = 100,
  int kamar = 5,
  int kamarMandi = 3,
  int usia = 0,
}) {
  return BudgetSpecification(
    luasM2: luasM2,
    luasBangunan: 80,
    jumlahKamar: kamar,
    jumlahKamarMandi: kamarMandi,
    usiaBangunan: usia,
  );
}

BudgetPrediction _opsi({
  required int harga,
  required int budget,
  required String posisi,
  String? label,
  BudgetSpecification? spesifikasi,
}) {
  final selisih = harga - budget;
  return BudgetPrediction(
    estimasiHarga: harga,
    estimasiString: 'Rp ${harga ~/ 1000000} juta',
    kategori: harga >= 500000000 ? 'Mahal' : 'Murah',
    confidence: 0.8,
    selisih: selisih,
    selisihString: 'Selisih ${formatRupiah(selisih.abs())}',
    selisihPersen: selisih / budget * 100,
    posisi: posisi,
    spesifikasi: spesifikasi ?? _spek(),
    label: label,
  );
}

BudgetResult _hasil({
  int budget = 500000000,
  String mode = 'rekomendasi',
  BudgetPrediction? prediksi,
  List<BudgetPrediction> opsi = const [],
  bool cukupData = true,
}) {
  return BudgetResult(
    mode: mode,
    budget: budget,
    budgetString: 'Rp 500 juta',
    lokasi: 'Bekasi',
    provinsi: 'Jawa Barat',
    cukupData: cukupData,
    profil: const BudgetProfile(n: 120),
    prediksi: prediksi,
    opsi: opsi,
  );
}

/// Repository palsu: riwayat disimpan di memori.
class _FakePredictionRepository implements PredictionRepository {
  List<Prediction> tersimpan = const [];
  int simpanCalls = 0;

  @override
  Future<({List<Prediction> history, Failure? failure})> getHistory() async =>
      (history: tersimpan, failure: null);

  @override
  Future<Failure?> saveHistory(List<Prediction> history) async {
    simpanCalls++;
    tersimpan = List<Prediction>.from(history);
    return null;
  }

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
  }) => throw UnimplementedError();

  @override
  Future<Failure?> clearHistory() async => null;

  @override
  Future<Map<String, dynamic>?> loadDraft() async => null;

  @override
  Future<void> saveDraft(Map<String, dynamic> draft) async {}
}

class _FakeBudgetRepository implements BudgetRepository {
  _FakeBudgetRepository(this._hasil);

  final BudgetResult _hasil;
  Failure? failure;

  @override
  Future<({BudgetResult? result, Failure? failure})> recommend({
    required int budget,
    required String lokasi,
    double? luasM2,
    double? luasBangunan,
    int? jumlahKamar,
    int? jumlahKamarMandi,
    int? usiaBangunan,
  }) async => (result: failure == null ? _hasil : null, failure: failure);
}

void main() {
  group('pilihPrediksiBudget', () {
    test('mode tepat memakai prediksi tunggal', () {
      final p = _opsi(harga: 480000000, budget: 500000000, posisi: 'di_bawah');
      final hasil = _hasil(mode: 'tepat', prediksi: p);
      expect(pilihPrediksiBudget(hasil), same(p));
    });

    test('mengutamakan opsi yang sesuai budget', () {
      final hasil = _hasil(
        opsi: [
          _opsi(harga: 620000000, budget: 500000000, posisi: 'di_atas'),
          _opsi(harga: 495000000, budget: 500000000, posisi: 'sesuai'),
        ],
      );
      expect(pilihPrediksiBudget(hasil)?.estimasiHarga, 495000000);
    });

    test('tanpa opsi "sesuai" memilih selisih terkecil', () {
      final hasil = _hasil(
        opsi: [
          _opsi(harga: 620000000, budget: 500000000, posisi: 'di_atas'),
          _opsi(harga: 430000000, budget: 500000000, posisi: 'di_bawah'),
          _opsi(harga: 560000000, budget: 500000000, posisi: 'di_atas'),
        ],
      );
      expect(pilihPrediksiBudget(hasil)?.estimasiHarga, 560000000);
    });

    test('selisih seri memilih harga lebih murah', () {
      final hasil = _hasil(
        opsi: [
          _opsi(harga: 560000000, budget: 500000000, posisi: 'di_atas'),
          _opsi(harga: 440000000, budget: 500000000, posisi: 'di_bawah'),
        ],
      );
      expect(pilihPrediksiBudget(hasil)?.estimasiHarga, 440000000);
    });

    test('hasil kosong tidak menghasilkan entri', () {
      expect(pilihPrediksiBudget(_hasil()), isNull);
      expect(predictionDariBudget(_hasil()), isNull);
    });
  });

  group('predictionDariBudget', () {
    test('memetakan spesifikasi, lokasi, dan penanda sumber', () {
      final waktu = DateTime(2026, 12, 13, 9, 30);
      final hasil = _hasil(
        mode: 'tepat',
        prediksi: _opsi(
          harga: 1081900000,
          budget: 500000000,
          posisi: 'di_atas',
          spesifikasi: _spek(luasM2: 100, kamar: 5, kamarMandi: 3, usia: 0),
        ),
      );
      final entri = predictionDariBudget(hasil, sekarang: waktu)!;

      expect(entri.clientId, startsWith('local:'));
      expect(entri.sumber, 'budget');
      expect(entri.dariBudget, isTrue);
      expect(entri.budget, 500000000);
      expect(entri.lokasi, 'Bekasi');
      expect(entri.provinsi, 'Jawa Barat');
      expect(entri.lokasiDidukung, isTrue);
      expect(entri.luasM2, 100);
      expect(entri.jumlahKamar, 5);
      expect(entri.kondisi, 'Baru');
      expect(entri.estimasiHarga, 1081900000);
      expect(entri.kategori, 'Mahal');
      expect(entri.rentangBawah, isEmpty);
      expect(entri.createdAt, waktu);
    });

    test('usia bangunan > 0 menjadi kondisi Bekas', () {
      final entri = predictionDariBudget(
        _hasil(
          mode: 'tepat',
          prediksi: _opsi(
            harga: 500000000,
            budget: 500000000,
            posisi: 'sesuai',
            spesifikasi: _spek(usia: 12),
          ),
        ),
      )!;
      expect(entri.kondisi, 'Bekas');
      expect(entri.usiaBangunan, 12);
    });

    test('cukup_data kota terbawa sebagai lokasiDidukung', () {
      final entri = predictionDariBudget(
        _hasil(
          mode: 'tepat',
          cukupData: false,
          prediksi: _opsi(harga: 500000000, budget: 500000000, posisi: 'sesuai'),
        ),
      )!;
      expect(entri.lokasiDidukung, isFalse);
    });
  });

  group('duplikatEntriBudget', () {
    Prediction entri({int harga = 500000000, DateTime? waktu}) =>
        predictionDariBudget(
          _hasil(
            mode: 'tepat',
            prediksi: _opsi(
              harga: harga,
              budget: 500000000,
              posisi: 'sesuai',
            ),
          ),
          sekarang: waktu ?? DateTime(2026, 12, 13, 10),
        )!;

    test('isian sama dalam 60 detik dianggap duplikat', () {
      final awal = entri();
      final baru = entri(waktu: DateTime(2026, 12, 13, 10, 0, 40));
      expect(duplikatEntriBudget([awal], baru), isTrue);
    });

    test('lewat 60 detik disimpan lagi', () {
      final awal = entri();
      final baru = entri(waktu: DateTime(2026, 12, 13, 10, 5));
      expect(duplikatEntriBudget([awal], baru), isFalse);
    });

    test('harga berbeda bukan duplikat', () {
      final awal = entri();
      final baru = entri(harga: 620000000, waktu: DateTime(2026, 12, 13, 10));
      expect(duplikatEntriBudget([awal], baru), isFalse);
    });

    test('entri terakhir dari fitur prediksi bukan pembanding', () {
      final awal = entri();
      final dariPrediksi = Prediction(
        luasM2: awal.luasM2,
        luasBangunan: awal.luasBangunan,
        jumlahKamar: awal.jumlahKamar,
        jumlahKamarMandi: awal.jumlahKamarMandi,
        usiaBangunan: awal.usiaBangunan,
        kondisi: awal.kondisi,
        lokasi: awal.lokasi,
        provinsi: awal.provinsi,
        lokasiDidukung: awal.lokasiDidukung,
        estimasiHarga: awal.estimasiHarga,
        estimasiString: awal.estimasiString,
        rentangBawah: '',
        rentangAtas: '',
        kategori: awal.kategori,
        confidence: awal.confidence,
        createdAt: awal.createdAt,
      );
      final baru = entri(waktu: DateTime(2026, 12, 13, 10));
      expect(duplikatEntriBudget([dariPrediksi], baru), isFalse);
    });
  });

  group('formatRupiahRingkas', () {
    test('memakai satuan jt dan M', () {
      expect(formatRupiahRingkas(500000000), 'Rp 500 jt');
      expect(formatRupiahRingkas(1250000000), 'Rp 1,25 M');
      expect(formatRupiahRingkas(750000), 'Rp 750 rb');
      expect(formatRupiahRingkas(4500000000000), 'Rp 4,5 T');
    });
  });

  group('wiring provider', () {
    test('hasil budget tercatat di riwayat prediksi', () async {
      final predictionRepo = _FakePredictionRepository();
      final budgetRepo = _FakeBudgetRepository(
        _hasil(
          mode: 'tepat',
          prediksi: _opsi(harga: 480000000, budget: 500000000, posisi: 'di_bawah'),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          accountScopeProvider.overrideWithValue('id:uji'),
          predictionRepositoryProvider.overrideWithValue(predictionRepo),
          budgetRepositoryProvider.overrideWithValue(budgetRepo),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(budgetControllerProvider.notifier)
          .cari(budget: 500000000, lokasi: 'Bekasi');

      final riwayat = container.read(predictionControllerProvider).history;
      expect(riwayat, hasLength(1));
      expect(riwayat.single.dariBudget, isTrue);
      expect(riwayat.single.budget, 500000000);
      expect(riwayat.single.estimasiHarga, 480000000);
      expect(predictionRepo.simpanCalls, 1);
    });

    test('pencarian budget berulang cepat tidak menggandakan riwayat', () async {
      final predictionRepo = _FakePredictionRepository();
      final budgetRepo = _FakeBudgetRepository(
        _hasil(
          mode: 'tepat',
          prediksi: _opsi(harga: 480000000, budget: 500000000, posisi: 'di_bawah'),
        ),
      );
      final container = ProviderContainer(
        overrides: [
          accountScopeProvider.overrideWithValue('id:uji'),
          predictionRepositoryProvider.overrideWithValue(predictionRepo),
          budgetRepositoryProvider.overrideWithValue(budgetRepo),
        ],
      );
      addTearDown(container.dispose);

      final notifier = container.read(budgetControllerProvider.notifier);
      await notifier.cari(budget: 500000000, lokasi: 'Bekasi');
      await notifier.cari(budget: 500000000, lokasi: 'Bekasi');

      expect(container.read(predictionControllerProvider).history, hasLength(1));
      expect(predictionRepo.simpanCalls, 1);
    });

    test('rekomendasi gagal tidak mencatat riwayat', () async {
      final predictionRepo = _FakePredictionRepository();
      final budgetRepo = _FakeBudgetRepository(_hasil())
        ..failure = const NetworkFailure('layanan rekomendasi tidak tersedia');
      final container = ProviderContainer(
        overrides: [
          accountScopeProvider.overrideWithValue('id:uji'),
          predictionRepositoryProvider.overrideWithValue(predictionRepo),
          budgetRepositoryProvider.overrideWithValue(budgetRepo),
        ],
      );
      addTearDown(container.dispose);

      await container
          .read(budgetControllerProvider.notifier)
          .cari(budget: 500000000, lokasi: 'Bekasi');

      expect(container.read(predictionControllerProvider).history, isEmpty);
      expect(predictionRepo.simpanCalls, 0);
    });
  });
}

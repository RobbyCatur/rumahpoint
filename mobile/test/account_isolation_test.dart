import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:rumahpoint/core/account_scope.dart';
import 'package:rumahpoint/features/auth/presentation/providers/auth_providers.dart';
import 'package:rumahpoint/features/budget/presentation/providers/budget_providers.dart';
import 'package:rumahpoint/features/prediction/data/datasources/prediction_draft_datasource.dart';
import 'package:rumahpoint/features/prediction/data/datasources/prediction_remote_datasource.dart';
import 'package:rumahpoint/features/prediction/data/models/prediction_model.dart';
import 'package:rumahpoint/features/prediction/data/repositories/prediction_repository_impl.dart';
import 'package:rumahpoint/features/prediction/data/repositories/wilayah_preference_repository_impl.dart';
import 'package:rumahpoint/features/prediction/presentation/providers/prediction_providers.dart';
import 'package:rumahpoint/features/user/data/repositories/user_repository_impl.dart';
import 'package:rumahpoint/features/user/presentation/providers/user_providers.dart';
import 'support/auth_fakes.dart';

PredictionModel sample() => PredictionModel(
  luasM2: 100,
  luasBangunan: 80,
  jumlahKamar: 3,
  jumlahKamarMandi: 2,
  lokasi: 'Bekasi',
  provinsi: 'Jawa Barat',
  lokasiDidukung: true,
  estimasiHarga: 500000000,
  estimasiString: 'Rp500 juta',
  rentangBawah: '',
  rentangAtas: '',
  kategori: 'Murah',
  confidence: 0.9,
  createdAt: DateTime(2026),
);
PredictionRepositoryImpl repo(String? scope) => PredictionRepositoryImpl(
  PredictionRemoteDatasource(),
  PredictionDraftDatasource(accountScope: scope),
  accountScope: scope,
);

class DelayedRemote extends PredictionRemoteDatasource {
  final pending = Completer<Map<String, dynamic>>();
  final started = Completer<void>();
  @override
  Future<Map<String, dynamic>> predict({
    required double luasM2,
    required double luasBangunan,
    required int jumlahKamar,
    required int jumlahKamarMandi,
    required String lokasi,
  }) {
    started.complete();
    return pending.future;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'Cache riwayat lama tetap terbaca tanpa menyimpan kondisi atau usia',
    () async {
      final legacy = sample().toMap()
        ..['usiaBangunan'] = 10
        ..['kondisi'] = 'Bekas';

      final restored = PredictionModel.fromMap(legacy);
      final serialized = restored.toMap();

      expect(serialized.containsKey('usiaBangunan'), isFalse);
      expect(serialized.containsKey('kondisi'), isFalse);
    },
  );

  test('Cache A dan B terpisah, menghapus B tidak memengaruhi A', () async {
    final a = repo('id:1'), b = repo('id:2');
    const photoA = UserRepositoryImpl(accountScope: 'id:1');
    const photoB = UserRepositoryImpl(accountScope: 'id:2');
    final regionA = WilayahPreferenceRepositoryImpl(accountScope: 'id:1');
    final regionB = WilayahPreferenceRepositoryImpl(accountScope: 'id:2');
    await a.saveHistory([sample()]);
    await a.saveDraft({'lt': 200});
    await photoA.updateProfilePhoto('foto-A');
    await regionA.simpan(nama: 'Bekasi', provinsi: 'Jawa Barat');
    expect((await b.getHistory()).history, isEmpty);
    expect(await b.loadDraft(), isNull);
    expect(await photoB.getProfilePhoto(), isNull);
    expect(await regionB.baca(), isNull);
    await b.saveHistory([sample()]);
    await photoB.updateProfilePhoto('foto-B');
    await b.clearHistory();
    await photoB.updateProfilePhoto(null);
    expect((await a.getHistory()).history, hasLength(1));
    expect((await a.loadDraft())!['lt'], 200);
    expect(await photoA.getProfilePhoto(), 'foto-A');
    expect((await regionA.baca())!.nama, 'Bekasi');
  });
  test(
    'Cache lama tanpa pemilik tidak diambil akun baru atau tanpa sesi',
    () async {
      SharedPreferences.setMockInitialValues({
        'rp_history': [jsonEncode(sample().toMap())],
        'rp_draft': jsonEncode({'lt': 333}),
        'rp_profile_photo': 'foto-lama',
        'rp_preferensi_wilayah': jsonEncode({
          'nama': 'Bekasi',
          'provinsi': 'Jawa Barat',
        }),
      });
      for (final scope in <String?>[null, 'id:baru']) {
        expect((await repo(scope).getHistory()).history, isEmpty);
        expect(await repo(scope).loadDraft(), isNull);
        expect(
          await UserRepositoryImpl(accountScope: scope).getProfilePhoto(),
          isNull,
        );
        expect(
          await WilayahPreferenceRepositoryImpl(accountScope: scope).baca(),
          isNull,
        );
      }
      await const UserRepositoryImpl().updateProfilePhoto('anonim');
      await PredictionDraftDatasource().saveDraft({'lt': 100});
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString('rp_profile_photo'), 'foto-lama');
      expect(jsonDecode(prefs.getString('rp_draft')!)['lt'], 333);
    },
  );
  test(
    'Pergantian A ke B ke A mereset hasil, budget, GPS dan memulihkan cache A',
    () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository.masuk(email: 'a@uji.id'),
          ),
        ],
      );
      addTearDown(container.dispose);
      container.read(authControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final subscription = container.listen(userProvider, (_, _) {});
      addTearDown(subscription.close);
      final scopeA = container.read(accountScopeProvider)!;
      await container.read(predictionRepositoryProvider).saveHistory([
        sample(),
      ]);
      await container.read(userProvider.notifier).updateProfilePhoto('foto-A');
      final controller = container.read(predictionControllerProvider.notifier);
      await controller.loadHistory();
      controller.select(sample());
      final budget = container.read(budgetControllerProvider.notifier);
      container.read(gpsPriorityProvider.notifier).state = true;
      await container.read(authControllerProvider.notifier).keluar();
      expect(container.read(accountScopeProvider), isNull);
      expect(container.read(predictionControllerProvider).history, isEmpty);
      expect(container.read(predictionControllerProvider).current, isNull);
      expect(
        container.read(budgetControllerProvider.notifier),
        isNot(same(budget)),
      );
      expect(container.read(gpsPriorityProvider), isFalse);
      await container
          .read(authControllerProvider.notifier)
          .masuk(email: 'b@uji.id', password: 'test');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(accountScopeProvider), isNot(scopeA));
      await container.read(predictionControllerProvider.notifier).loadHistory();
      expect(container.read(predictionControllerProvider).history, isEmpty);
      expect(container.read(userProvider).value!.avatarBase64, isNull);
      await container.read(authControllerProvider.notifier).keluar();
      await container
          .read(authControllerProvider.notifier)
          .masuk(email: 'a@uji.id', password: 'test');
      await Future<void>.delayed(Duration.zero);
      expect(container.read(accountScopeProvider), scopeA);
      await container.read(predictionControllerProvider.notifier).loadHistory();
      expect(
        container.read(predictionControllerProvider).history,
        hasLength(1),
      );
      expect(container.read(predictionControllerProvider).current, isNull);
      expect(container.read(userProvider).value!.avatarBase64, 'foto-A');
    },
  );
  test(
    'Respons sukses A yang terlambat setelah login B tidak masuk state atau cache B',
    () async {
      final remote = DelayedRemote();
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository.masuk(email: 'a@uji.id'),
          ),
          predictionRemoteDatasourceProvider.overrideWithValue(remote),
        ],
      );
      addTearDown(container.dispose);
      container.read(authControllerProvider);
      await Future<void>.delayed(Duration.zero);
      final controller = container.read(predictionControllerProvider.notifier);
      final task = controller.predict(
        luasM2: 100,
        luasBangunan: 80,
        jumlahKamar: 3,
        jumlahKamarMandi: 2,
        lokasi: 'Bekasi',
        provinsi: 'Jawa Barat',
        lokasiDidukung: true,
      );
      await remote.started.future;
      await container.read(authControllerProvider.notifier).keluar();
      await container
          .read(authControllerProvider.notifier)
          .masuk(email: 'b@uji.id', password: 'test');
      expect(container.read(predictionControllerProvider).current, isNull);
      remote.pending.complete({
        'input': {
          'luas_m2': 100,
          'luas_bangunan': 80,
          'jumlah_kamar': 3,
          'jumlah_kamar_mandi': 2,
          'lokasi': 'Bekasi',
        },
        'estimasi_harga_rupiah': 500000000,
        'estimasi_harga_string': 'Rp500 juta',
        'kategori_harga': 'Murah',
        'confidence': 0.9,
      });
      await task;
      expect(container.read(predictionControllerProvider).current, isNull);
      expect(
        (await container.read(predictionRepositoryProvider).getHistory())
            .history,
        isEmpty,
      );
      final prefs = await SharedPreferences.getInstance();
      expect(
        prefs.getKeys().where((key) => key.startsWith('rp_history')),
        isEmpty,
      );
    },
  );
  test(
    'Satu baris cache rusak tidak menghilangkan riwayat lain yang valid',
    () async {
      SharedPreferences.setMockInitialValues({
        'rp_history_account_id:1': [jsonEncode(sample().toMap()), 'rusak'],
      });
      final result = await repo('id:1').getHistory();
      expect(result.history, hasLength(1));
      expect(result.failure, isNotNull);
    },
  );

  test(
    'Ubah username mempertahankan accountScope, riwayat, draft, dan foto profil lokal',
    () async {
      final container = ProviderContainer(
        overrides: [
          authRepositoryProvider.overrideWithValue(
            FakeAuthRepository.masuk(nama: 'ratna', email: 'ratna@uji.id'),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(authControllerProvider);
      await Future<void>.delayed(Duration.zero);

      final userSub = container.listen(userProvider, (_, _) {});
      addTearDown(userSub.close);

      final scopeAwal = container.read(accountScopeProvider);
      expect(scopeAwal, isNotNull);

      final predRepo = container.read(predictionRepositoryProvider);
      await predRepo.saveHistory([sample()]);
      await predRepo.saveDraft({'lt': 150});
      await container.read(userProvider.notifier).updateProfilePhoto('foto-A');

      final controller = container.read(predictionControllerProvider.notifier);
      await controller.loadHistory();
      expect(container.read(predictionControllerProvider).history, hasLength(1));

      final failure = await container
          .read(authControllerProvider.notifier)
          .ubahNama('ratna_baru');

      expect(failure, isNull);
      expect(container.read(accountScopeProvider), scopeAwal);
      expect(container.read(predictionControllerProvider).history, hasLength(1));
      expect((await predRepo.loadDraft())!['lt'], 150);
      final user = container.read(userProvider).value!;
      expect(user.nama, 'ratna_baru');
      expect(user.avatarBase64, 'foto-A');
    },
  );
}

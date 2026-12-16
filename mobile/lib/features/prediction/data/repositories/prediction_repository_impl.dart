import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/account_sync.dart';
import '../../../../core/account_storage_lock.dart';
import '../../../../core/storage_keys.dart';

import '../../../../core/failures.dart';
import '../../domain/client_id.dart';
import '../../domain/entities/prediction.dart';
import '../../domain/repositories/prediction_repository.dart';
import '../datasources/prediction_draft_datasource.dart';
import '../datasources/prediction_remote_datasource.dart';
import '../models/prediction_model.dart';

/// Implementasi [PredictionRepository]: prediksi via cloud ML (Dio) dan
/// riwayat via cache lokal (SharedPreferences). Semua akses data mentah
/// (HTTP, JSON, storage) berhenti di sini.
class PredictionRepositoryImpl implements PredictionRepository {
  PredictionRepositoryImpl(
    this._remote,
    this._draft, {
    this.accountScope,
    this.sync,
  });

  final String? accountScope;
  final AccountSyncPort? sync;

  final PredictionRemoteDatasource _remote;
  final PredictionDraftDatasource _draft;

  String? get _keyHistory => accountStorageKey('rp_history', accountScope);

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
  }) async {
    try {
      final data = await _remote.predict(
        luasM2: luasM2,
        luasBangunan: luasBangunan,
        jumlahKamar: jumlahKamar,
        jumlahKamarMandi: jumlahKamarMandi,
        usiaBangunan: usiaBangunan,
        lokasi: lokasi,
      );
      final input = Map<String, dynamic>.from(data['input'] as Map);
      // Cloud ML tidak lagi memakai/mengembalikan usia_bangunan (bukan fitur model),
      // jadi nilai dari form disisipkan supaya riwayat tetap mencatat kondisi.
      input['usia_bangunan'] = usiaBangunan;
      return (
        prediction: PredictionModel.fromApiJson(
          data,
          input,
          kondisi: kondisi,
          provinsi: provinsi,
          lokasiDidukung: lokasiDidukung,
        ),
        failure: null,
      );
    } on DioException {
      return (
        prediction: null,
        failure: const NetworkFailure(
          'Tidak bisa menghubungi layanan prediksi. Periksa koneksi '
          'internetmu, lalu coba lagi.',
        ),
      );
    } catch (_) {
      return (
        prediction: null,
        failure: const NetworkFailure(
          'Prediksi belum berhasil diproses. Coba lagi beberapa saat lagi.',
        ),
      );
    }
  }

  @override
  Future<({List<Prediction> history, Failure? failure})> getHistory() async {
    final key = _keyHistory;
    if (key == null) return (history: const <Prediction>[], failure: null);
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(key) ?? [];
      final history = <Prediction>[];
      var corrupt = false;
      for (final row in raw) {
        try {
          history.add(
            PredictionModel.fromMap(
              Map<String, dynamic>.from(jsonDecode(row) as Map),
            ),
          );
        } catch (_) {
          corrupt = true;
        }
      }
      return (
        history: history,
        failure: corrupt
            ? const LocalFailure('Sebagian riwayat tidak dapat dibaca.')
            : null,
      );
    } catch (e) {
      return (
        history: const <Prediction>[],
        failure: LocalFailure('Gagal membaca riwayat: $e'),
      );
    }
  }

  @override
  Future<Failure?> saveHistory(List<Prediction> history) async {
    final key = _keyHistory;
    if (key == null) return const LocalFailure('Masuk untuk mengubah riwayat.');
    try {
      final models = _asModels(history);
      await AccountStorageLock.run(accountScope, () async {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setStringList(
          key,
          models.map((m) => jsonEncode(m.toMap())).toList(),
        );
      });
      final sync = this.sync;
      if (sync != null) {
        // Enqueue dari hasil konversi yang sama dengan yang ditulis ke cache:
        // entri non-model (mis. rekomendasi budget) baru punya `clientId`
        // setelah dilewatkan `_toModel`, dan ID itu harus identik di keduanya.
        for (final m in models) {
          if (m.clientId != null) await sync.enqueueHistory(m);
        }
      }
      return null;
    } catch (e) {
      return LocalFailure('Gagal menyimpan riwayat: $e');
    }
  }

  List<PredictionModel> _asModels(List<Prediction> history) => history
      .map((p) => p is PredictionModel ? p : _toModel(p))
      .toList();

  @override
  Future<Failure?> clearHistory() async {
    final key = _keyHistory;
    if (key == null) return const LocalFailure('Masuk untuk mengubah riwayat.');
    try {
      await AccountStorageLock.run(accountScope, () async {
        final prefs = await SharedPreferences.getInstance();
        final raw = prefs.getStringList(key) ?? const <String>[];
        final clientIds = <String>[];
        for (final row in raw) {
          try {
            final id = PredictionModel.fromMap(
              Map<String, dynamic>.from(jsonDecode(row) as Map),
            ).clientId;
            if (id != null) clientIds.add(id);
          } catch (_) {}
        }
        await prefs.remove(key);
        final sync = this.sync;
        if (sync != null) {
          for (final id in clientIds) {
            await sync.enqueueHistoryDelete(id);
          }
        }
      });
      return null;
    } catch (e) {
      return LocalFailure('Gagal menghapus riwayat: $e');
    }
  }

  @override
  Future<Map<String, dynamic>?> loadDraft() => _draft.loadDraft();

  @override
  Future<void> saveDraft(Map<String, dynamic> draft) async {
    await _draft.saveDraft(draft);
    final sync = this.sync;
    if (sync != null) await sync.enqueueProfile('draft', draft);
  }

  PredictionModel _toModel(Prediction p) => PredictionModel(
    clientId: p.clientId ?? generateClientId(),
    luasM2: p.luasM2,
    luasBangunan: p.luasBangunan,
    jumlahKamar: p.jumlahKamar,
    jumlahKamarMandi: p.jumlahKamarMandi,
    usiaBangunan: p.usiaBangunan,
    kondisi: p.kondisi,
    lokasi: p.lokasi,
    provinsi: p.provinsi,
    lokasiDidukung: p.lokasiDidukung,
    estimasiHarga: p.estimasiHarga,
    estimasiString: p.estimasiString,
    rentangBawah: p.rentangBawah,
    rentangAtas: p.rentangAtas,
    kategori: p.kategori,
    confidence: p.confidence,
    createdAt: p.createdAt,
    sumber: p.sumber,
    budget: p.budget,
  );
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/entities/prediction.dart';
import '../../domain/repositories/prediction_repository.dart';
import '../../domain/usecases/get_prediction_history.dart';

/// Controller prediksi untuk UI. Bergantung pada ABSTRAKSI
/// ([PredictionRepository] + use case), bukan Dio/SharedPreferences —
/// sehingga bisa diuji dengan fake dan tidak tahu detail data layer.
class PredictionController extends StateNotifier<PredictionState> {
  PredictionController(this._repository, this._getHistory)
    : super(const PredictionState());

  final PredictionRepository _repository;
  final GetPredictionHistory _getHistory;

  Future<void>? _historyLoad;

  Future<void> loadHistory() => _historyLoad ??= _loadHistory();

  Future<void> _loadHistory() async {
    final result = await _getHistory();
    if (!mounted) return;
    state = state.copyWith(
      history: result.history,
      error: result.failure?.message,
    );
  }

  /// Baca draft form (autosave) — null bila belum ada.
  Future<Map<String, dynamic>?> loadDraft() => _repository.loadDraft();

  /// Simpan draft form (autosave).
  Future<void> saveDraft(Map<String, dynamic> draft) =>
      _repository.saveDraft(draft);

  Future<void> predict({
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
    if (state.loading) return;
    state = state.copyWith(loading: true, clearError: true, clearCurrent: true);
    await loadHistory();
    if (!mounted) return;
    final result = await _repository.predict(
      luasM2: luasM2,
      luasBangunan: luasBangunan,
      jumlahKamar: jumlahKamar,
      jumlahKamarMandi: jumlahKamarMandi,
      usiaBangunan: usiaBangunan,
      kondisi: kondisi,
      lokasi: lokasi,
      provinsi: provinsi,
      lokasiDidukung: lokasiDidukung,
    );

    if (!mounted) return;
    if (result.failure != null || result.prediction == null) {
      state = state.copyWith(
        loading: false,
        error:
            result.failure?.message ?? 'Prediksi belum berhasil. Coba lagi ya.',
      );
      return;
    }

    final prediction = result.prediction!;
    await simpanRiwayat(prediction);
  }

  /// Tambahkan satu entri riwayat (prediksi maupun rekomendasi budget).
  ///
  /// Dipakai juga oleh [BudgetController] lewat callback di provider, supaya
  /// hasil budget masuk riwayat yang sama: lokal (SharedPreferences) dan
  /// server lewat sinkronisasi akun.
  Future<void> simpanRiwayat(Prediction prediction) async {
    await loadHistory();
    if (!mounted) return;
    final history = [...state.history, prediction];
    final failure = await _repository.saveHistory(history);
    if (!mounted) return;
    state = state.copyWith(
      loading: false,
      error: failure?.message,
      clearError: failure == null,
      current: prediction,
      history: history,
    );
  }

  /// Pilih satu entri riwayat untuk ditampilkan ulang di halaman hasil.
  void select(Prediction p) {
    state = state.copyWith(current: p);
  }

  Future<void> clearHistory() async {
    await loadHistory();
    if (!mounted || state.loading) return;
    final failure = await _repository.clearHistory();
    if (!mounted) return;
    if (failure == null) {
      state = state.copyWith(history: const [], clearCurrent: true);
    }
  }
}

class PredictionState {
  const PredictionState({
    this.loading = false,
    this.current,
    this.error,
    this.history = const [],
  });

  final bool loading;
  final Prediction? current;
  final String? error;
  final List<Prediction> history;

  PredictionState copyWith({
    bool? loading,
    Prediction? current,
    String? error,
    bool clearError = false,
    bool clearCurrent = false,
    List<Prediction>? history,
  }) {
    return PredictionState(
      loading: loading ?? this.loading,
      current: clearCurrent ? null : (current ?? this.current),
      error: clearError ? null : (error ?? this.error),
      history: history ?? this.history,
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/tutorial_store.dart';

/// Satu-satunya tempat membuat [TutorialStore] untuk UI.
final tutorialStoreProvider = Provider<TutorialStore>((ref) {
  return TutorialStore();
});

/// Antrean agar dua halaman yang terbangun bersamaan tidak menumpuk dialog
/// panduan.
///
/// Dulu antrean ini berupa `static` di `TutorialGate`. Itu membuat statusnya
/// hidup lebih lama dari pemiliknya (dan dari satu sesi aplikasi ke sesi
/// berikutnya), sehingga satu panduan yang tidak pernah ditutup bisa
/// menghentikan semua panduan selanjutnya. Sekarang antrean dimiliki
/// `ProviderScope`: ikut dibuang saat aplikasi dibangun ulang.
class TutorialQueue {
  Future<void> _tail = Future<void>.value();

  /// Jalankan [task] setelah semua tugas sebelumnya selesai.
  Future<void> add(Future<void> Function() task) {
    final next = _tail.then((_) => task());
    _tail = next.catchError((_) {});
    return next;
  }
}

final tutorialQueueProvider = Provider<TutorialQueue>((ref) {
  return TutorialQueue();
});

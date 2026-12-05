import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../domain/tutorial_target.dart';

/// Kumpulan `GlobalKey` yang dipasang layar pada widget yang bisa ditunjuk
/// panduan.
///
/// Dibuat sekali dan stabil: panduan mengukur posisi widget lewat key ini
/// (`currentContext` → `RenderBox`), jadi key tidak boleh berganti antar
/// rebuild. Satu target dipakai satu layar saja, sehingga tidak ada bentrok
/// meskipun `StatefulShellRoute` menjaga Beranda/Riwayat/Profil tetap hidup
/// bersamaan.
class TutorialAnchors {
  final Map<TutorialTarget, GlobalKey> _keys = {
    for (final target in TutorialTarget.values)
      target: GlobalKey(debugLabel: 'tutorial-${target.name}'),
  };

  GlobalKey keyFor(TutorialTarget target) => _keys[target]!;
}

final tutorialAnchorsProvider = Provider<TutorialAnchors>((ref) {
  return TutorialAnchors();
});

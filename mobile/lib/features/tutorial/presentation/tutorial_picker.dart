import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../theme.dart';
import '../domain/tutorial_page.dart';
import 'tutorial_dialog.dart';

/// Pilih panduan yang ingin diputar ulang dari halaman Beranda.
Future<void> showTutorialPicker(BuildContext context) async {
  final page = await showModalBottomSheet<TutorialPage>(
    context: context,
    showDragHandle: true,
    builder: (sheetContext) {
      final tone = AppTone.of(sheetContext);
      return SafeArea(
        child: SingleChildScrollView(
          // Tiga baris pilihan + judul tidak selalu muat di layar pendek
          // atau saat ukuran teks sistem diperbesar; dulu meluber.
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Panduan Aplikasi',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: tone.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Putar ulang panduan singkat untuk tiap halaman.',
                        style: TextStyle(fontSize: 12.5, color: tone.textMuted),
                      ),
                    ],
                  ),
                ),
                for (final p in TutorialPage.values)
                  ListTile(
                    leading: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: tone.tintBg,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(_iconFor(p), color: tone.accent, size: 20),
                    ),
                    title: Text(
                      'Panduan ${p.label}',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: tone.text,
                      ),
                    ),
                    subtitle: Text(
                      _subtitleFor(p),
                      style: TextStyle(fontSize: 12, color: tone.textMuted),
                    ),
                    trailing: Icon(
                      Icons.play_circle_outline_rounded,
                      color: tone.accent,
                      size: 22,
                    ),
                    onTap: () => Navigator.of(sheetContext).pop(p),
                  ),
              ],
            ),
          ),
        ),
      );
    },
  );

  if (page != null && context.mounted) {
    // Panduan menyorot widget asli halaman yang bersangkutan, jadi halaman
    // itu harus terlihat dulu. Tanpa ini, memutar ulang "Panduan Beranda"
    // dari Profil hanya bisa menampilkan kartu di tengah tanpa sorotan
    // (cabang Beranda sedang tidak aktif).
    final router = GoRouter.of(context);
    if (router.state.uri.path != _pathFor(page)) {
      router.go(_pathFor(page));
      // Tunggu cabang tujuan benar-benar terpasang dan terlihat sebelum
      // overlay mengukur posisi widget.
      await Future<void>.delayed(const Duration(milliseconds: 260));
      if (!context.mounted) return;
    }
    await showTutorialDialog(context, page: page);
  }
}

String _pathFor(TutorialPage page) => switch (page) {
  TutorialPage.beranda => '/beranda',
  TutorialPage.riwayat => '/riwayat',
  TutorialPage.profil => '/profil',
};

IconData _iconFor(TutorialPage page) => switch (page) {
  TutorialPage.beranda => Icons.home_rounded,
  TutorialPage.riwayat => Icons.history_rounded,
  TutorialPage.profil => Icons.person_rounded,
};

String _subtitleFor(TutorialPage page) => switch (page) {
  TutorialPage.beranda => 'Kartu budget, prediksi, dan hasil terakhir.',
  TutorialPage.riwayat => 'Kartu riwayat, filter, dan pencarian.',
  TutorialPage.profil => 'Kartu profil, pengaturan aplikasi, dan bantuan.',
};

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/ui/app_widgets.dart';
import '../features/auth/presentation/providers/auth_providers.dart';
import '../features/prediction/domain/entities/prediction.dart';
import '../features/prediction/domain/share_text.dart';
import '../features/prediction/presentation/providers/prediction_providers.dart';
import '../features/tutorial/domain/tutorial_target.dart';
import '../features/tutorial/presentation/tutorial_anchors.dart';
import '../features/tutorial/presentation/tutorial_picker.dart';
import '../theme.dart';

class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  static String _sapaan() {
    final h = DateTime.now().hour;
    if (h >= 4 && h < 11) return 'Selamat pagi';
    if (h >= 11 && h < 15) return 'Selamat siang';
    if (h >= 15 && h < 19) return 'Selamat sore';
    return 'Selamat malam';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = AppTone.of(context);
    final user = ref.watch(authControllerProvider).user;
    final history = ref.watch(predictionControllerProvider).history;
    final namaLengkap = user?.nama.trim() ?? '';
    final nama = namaLengkap.isEmpty
        ? null
        : namaLengkap.split(RegExp(r'\s+')).first;
    final sapaan = nama == null ? _sapaan() : '${_sapaan()}, $nama';
    final terbaru = history.reversed.take(3).toList();
    // Key stabil untuk panduan: `TutorialOverlay` mengukur posisi widget yang
    // sedang dijelaskan lewat key ini.
    final anchors = ref.read(tutorialAnchorsProvider);

    return Scaffold(
      body: SafeArea(
        child: AppPage(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 32),
          children: [
            _BrandBar(onHelp: () => showTutorialPicker(context)),
            const SizedBox(height: 20),
            PageIntro(eyebrow: sapaan, title: 'Cari rumah'),
            const SizedBox(height: 16),
            _ActionRow(
              key: anchors.keyFor(TutorialTarget.kartuBudget),
              icon: Icons.payments_outlined,
              title: 'Cari dari budget',
              subtitle: 'Pilihan sesuai budget dan lokasi.',
              semanticLabel: 'Cari properti dari budget',
              variant: AppCardVariant.highlight,
              onTap: () => context.push('/budget'),
            ),
            const SizedBox(height: 10),
            _ActionRow(
              key: anchors.keyFor(TutorialTarget.kartuPrediksi),
              icon: Icons.home_work_outlined,
              title: 'Cek harga rumah',
              subtitle: 'Estimasi dari detail properti.',
              semanticLabel: 'Cek harga sebuah rumah',
              onTap: () => context.push('/prediksi'),
            ),
            KeyedSubtree(
              key: anchors.keyFor(TutorialTarget.riwayatTerbaru),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'Terakhir dihitung',
                    topSpace: AppSpace.lg,
                    action: history.isEmpty
                        ? null
                        : TextButton(
                            onPressed: () => context.go('/riwayat'),
                            child: const Text('Lihat semua'),
                          ),
                  ),
                  if (terbaru.isEmpty)
                    AppCard(
                      variant: AppCardVariant.muted,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Belum ada perhitungan',
                            style: Theme.of(
                              context,
                            ).textTheme.titleSmall?.copyWith(color: tone.text),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'Hasil cek harga dan rekomendasi budget '
                            'muncul di sini.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tone.textMuted, height: 1.5),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      children: [
                        for (var i = 0; i < terbaru.length; i++) ...[
                          if (i > 0) const SizedBox(height: 8),
                          _RecentRow(prediction: terbaru[i]),
                        ],
                      ],
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Estimasi sebagai panduan, bukan penilaian resmi.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _BrandBar extends StatelessWidget {
  const _BrandBar({required this.onHelp});

  final VoidCallback onHelp;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(10),
          child: Image.asset(
            'assets/rumahpoint.png',
            width: 34,
            height: 34,
            errorBuilder: (_, _, _) => Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: tone.primary,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.home_work_rounded,
                size: 18,
                color: tone.onPrimary,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'RumahPoint',
            style: Theme.of(context).textTheme.titleMedium?.copyWith(
              color: tone.text,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.2,
            ),
          ),
        ),
        IconButton(
          onPressed: onHelp,
          tooltip: 'Panduan aplikasi',
          icon: const Icon(Icons.help_outline_rounded),
        ),
      ],
    );
  }
}

/// Satu baris fitur di Beranda. Dipakai dua kali (budget & cek harga) supaya
/// bentuk, ikon, dan panahnya seragam; bedanya hanya latar kartu: budget
/// memakai `highlight` karena itu jalur yang paling sering dipakai orang yang
/// belum punya rumah incaran.
class _ActionRow extends StatelessWidget {
  const _ActionRow({
    super.key,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.semanticLabel,
    required this.onTap,
    this.variant = AppCardVariant.plain,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final String semanticLabel;
  final VoidCallback onTap;
  final AppCardVariant variant;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final utama = variant == AppCardVariant.highlight;
    return AppCard(
      variant: variant,
      onTap: onTap,
      semanticLabel: semanticLabel,
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 12),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: utama ? tone.surface : tone.surfaceAlt,
              borderRadius: BorderRadius.circular(11),
              border: utama ? Border.all(color: tone.tintBorder) : null,
            ),
            child: Icon(
              icon,
              size: 20,
              color: utama ? tone.tintText : tone.textSoft,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: tone.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tone.textMuted,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 22, color: tone.textMuted),
        ],
      ),
    );
  }
}

class _RecentRow extends ConsumerWidget {
  const _RecentRow({required this.prediction});

  final Prediction prediction;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = AppTone.of(context);
    final murah = prediction.kategori.toLowerCase() == 'murah';
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: () {
        ref.read(predictionControllerProvider.notifier).select(prediction);
        context.push('/hasil');
      },
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: tone.surfaceAlt,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              prediction.dariBudget
                  ? Icons.payments_outlined
                  : Icons.home_outlined,
              size: 19,
              color: tone.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  predictionLocationLabel(prediction),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: tone.text),
                ),
                const SizedBox(height: 1),
                Text(
                  formatTanggal(prediction.createdAt),
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                prediction.estimasiString,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: tone.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                murah ? 'Murah' : 'Mahal',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: murah ? tone.positive : tone.negative,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

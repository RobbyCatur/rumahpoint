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
            const SizedBox(height: 28),
            PageIntro(eyebrow: sapaan, title: 'Cari rumah'),
            const SizedBox(height: 20),
            _BudgetTeaserCard(
              key: anchors.keyFor(TutorialTarget.kartuBudget),
              onTap: () => context.push('/budget'),
            ),
            const SizedBox(height: 12),
            _PredictionCard(
              key: anchors.keyFor(TutorialTarget.kartuPrediksi),
              onTap: () => context.push('/prediksi'),
            ),
            KeyedSubtree(
              key: anchors.keyFor(TutorialTarget.riwayatTerbaru),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SectionHeader(
                    title: 'Terakhir dihitung',
                    topSpace: AppSpace.xl,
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
                          const SizedBox(height: 4),
                          Text(
                            'Hasil prediksimu akan tersimpan di sini.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: tone.textMuted, height: 1.5),
                          ),
                          const SizedBox(height: 14),
                          AppButton(
                            label: 'Coba prediksi',
                            variant: AppButtonVariant.outline,
                            onPressed: () => context.push('/prediksi'),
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
            const SizedBox(height: 24),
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

/// Kartu fitur budget. Satu-satunya kartu berwarna penuh di Beranda, karena
/// ini jalur yang paling sering dipakai orang yang belum punya rumah incaran.
class _BudgetTeaserCard extends StatelessWidget {
  const _BudgetTeaserCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return AppCard(
      variant: AppCardVariant.highlight,
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      onTap: onTap,
      semanticLabel: 'Cari properti dari budget',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: tone.surface,
                  borderRadius: BorderRadius.circular(11),
                  border: Border.all(color: tone.tintBorder),
                ),
                child: Icon(
                  Icons.payments_outlined,
                  size: 21,
                  color: tone.tintText,
                ),
              ),
              const Spacer(),
              Icon(Icons.arrow_forward_rounded, size: 20, color: tone.tintText),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'Cari dari budget',
            style: Theme.of(
              context,
            ).textTheme.titleLarge?.copyWith(color: tone.text, fontSize: 20),
          ),
          const SizedBox(height: 6),
          Text(
            'Pilihan spesifikasi sesuai budget dan lokasi.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textSoft, height: 1.55),
          ),
        ],
      ),
    );
  }
}

class _PredictionCard extends StatelessWidget {
  const _PredictionCard({super.key, required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return AppCard(
      onTap: onTap,
      semanticLabel: 'Cek harga sebuah rumah',
      padding: const EdgeInsets.fromLTRB(18, 16, 16, 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cek harga rumah',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: tone.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  'Estimasi harga dari detail properti.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: tone.textMuted,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Icon(
              Icons.north_east_rounded,
              size: 19,
              color: tone.textMuted,
            ),
          ),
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
            child: Icon(Icons.home_outlined, size: 19, color: tone.textMuted),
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

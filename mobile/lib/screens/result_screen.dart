import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/ui/app_widgets.dart';
import '../features/prediction/domain/entities/prediction.dart';
import '../features/prediction/presentation/providers/prediction_providers.dart';
import '../features/prediction/presentation/widgets/share_result_sheet.dart';
import '../theme.dart';

/// Halaman hasil prediksi. Bisa digeser horizontal: kiri ke Riwayat,
/// kanan ke Beranda.
class ResultScreen extends ConsumerWidget {
  const ResultScreen({super.key});

  void _onSwipe(BuildContext context, DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v < -300) context.go('/riwayat');
    if (v > 300) context.go('/beranda');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(predictionControllerProvider).current;

    if (p == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Hasil estimasi')),
        body: AppEmptyState(
          icon: Icons.calculate_outlined,
          title: 'Belum ada hasil untuk ditampilkan',
          message:
              'Isi detail properti lebih dulu, lalu estimasi akan muncul '
              'di sini.',
          action: AppButton(
            label: 'Mulai prediksi',
            icon: Icons.arrow_forward_rounded,
            onPressed: () => context.go('/prediksi'),
          ),
        ),
      );
    }

    return GestureDetector(
      onHorizontalDragEnd: (d) => _onSwipe(context, d),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Hasil estimasi'),
          actions: [
            IconButton(
              onPressed: () => bagikanHasilPrediksi(
                context: context,
                ref: ref,
                prediction: p,
              ),
              icon: const Icon(Icons.ios_share_rounded),
              tooltip: 'Bagikan hasil',
            ),
          ],
        ),
        body: AppPage(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        p.provinsi.isEmpty
                            ? p.lokasi
                            : '${p.lokasi}, ${p.provinsi}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: AppTone.of(context).text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        formatTanggal(p.createdAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppTone.of(context).textMuted,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                StatusBadge(
                  label: p.kategori == 'Mahal'
                      ? 'Di atas median'
                      : p.kategori == 'Murah'
                      ? 'Di bawah median'
                      : p.kategori,
                  tone: StatusBadgeTone.accent,
                ),
              ],
            ),
            if (p.dariBudget && p.budget != null) ...[
              const SizedBox(height: 14),
              AppNote(
                icon: Icons.payments_outlined,
                message:
                    'Rekomendasi dari budget ${formatRupiah(p.budget!)}. '
                    'Spesifikasi ini yang paling mendekati anggaranmu.',
                tone: AppNoteTone.info,
              ),
            ],
            if (!p.lokasiDidukung) ...[
              const SizedBox(height: 14),
              const AppNote(
                message:
                    'Data historis untuk wilayah ini masih terbatas, jadi '
                    'hasilnya bisa jauh dari harga pasar sebenarnya.',
                tone: AppNoteTone.warning,
              ),
            ],
            const SizedBox(height: 16),
            _PriceCard(p: p),
            const SizedBox(height: 12),
            _DetailCard(p: p),
            const SizedBox(height: 16),
            AppButton(
              label: 'Bagikan hasil',
              icon: Icons.ios_share_rounded,
              variant: AppButtonVariant.outline,
              onPressed: () => bagikanHasilPrediksi(
                context: context,
                ref: ref,
                prediction: p,
              ),
            ),
            const SizedBox(height: 10),
            AppButton(
              label: 'Ubah detail properti',
              variant: AppButtonVariant.text,
              onPressed: () => context.go('/prediksi'),
            ),
            const SizedBox(height: 18),
            const _SwipeHint(),
            const SizedBox(height: 14),
            Text(
              'Hasil ini adalah perkiraan dari data historis, bukan penilaian '
              'resmi atau jaminan harga jual.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: AppTone.of(context).textMuted,
                fontSize: 11.5,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SwipeHint extends StatelessWidget {
  const _SwipeHint();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _HintItem(icon: Icons.arrow_back_rounded, label: 'Beranda'),
        ),
        Expanded(
          child: _HintItem(
            icon: Icons.arrow_forward_rounded,
            label: 'Riwayat',
            alignRight: true,
          ),
        ),
      ],
    );
  }
}

class _HintItem extends StatelessWidget {
  const _HintItem({
    required this.icon,
    required this.label,
    this.alignRight = false,
  });

  final IconData icon;
  final String label;
  final bool alignRight;

  @override
  Widget build(BuildContext context) {
    final muted = AppTone.of(context).textMuted;
    return Row(
      mainAxisAlignment: alignRight
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      children: [
        if (!alignRight) ...[
          Icon(icon, size: 15, color: muted),
          const SizedBox(width: 6),
        ],
        Text('Geser ke $label', style: TextStyle(fontSize: 11.5, color: muted)),
        if (alignRight) ...[
          const SizedBox(width: 6),
          Icon(icon, size: 15, color: muted),
        ],
      ],
    );
  }
}

class _PriceCard extends StatelessWidget {
  const _PriceCard({required this.p});

  final Prediction p;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final hasRentang = p.rentangBawah.isNotEmpty && p.rentangAtas.isNotEmpty;
    final confidenceLabel = p.confidence >= 0.75
        ? 'Tinggi'
        : p.confidence >= 0.5
        ? 'Sedang'
        : 'Rendah';

    return AppCard(
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Perkiraan harga',
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 6),
          Text(
            formatRupiah(p.estimasiHarga),
            style: Theme.of(context).textTheme.headlineMedium?.copyWith(
              color: tone.text,
              fontSize: 32,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.8,
            ),
          ),
          if (hasRentang) ...[
            const SizedBox(height: 6),
            Text(
              'Perkiraan rentang harga: ${p.rentangBawah} sampai ${p.rentangAtas}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
            ),
          ],
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Divider(height: 1),
          ),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Tingkat perkiraan',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(color: tone.text),
                ),
              ),
              StatusBadge(
                label: '$confidenceLabel · ${formatPersen(p.confidence)}',
                tone: p.confidence >= 0.5
                    ? StatusBadgeTone.positive
                    : StatusBadgeTone.negative,
              ),
            ],
          ),
          const SizedBox(height: 10),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: p.confidence.clamp(0.0, 1.0),
              minHeight: 6,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Menunjukkan seberapa kuat perkiraan ini didukung oleh data yang tersedia. '
            'Angka ini bukan jaminan bahwa harga akhir akan sama persis.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }
}

class _DetailCard extends StatelessWidget {
  const _DetailCard({required this.p});

  final Prediction p;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return AppCard(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Detail properti',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: tone.text),
          ),
          const SizedBox(height: 4),
          _Row(label: 'Luas tanah', value: '${formatLuas(p.luasM2)} m²'),
          _Row(
            label: 'Luas bangunan',
            value: '${formatLuas(p.luasBangunan)} m²',
          ),
          _Row(label: 'Kamar tidur', value: '${p.jumlahKamar}'),
          _Row(
            label: 'Kamar mandi',
            value: '${p.jumlahKamarMandi}',
            isLast: true,
          ),
        ],
      ),
    );
  }
}

class _Row extends StatelessWidget {
  const _Row({required this.label, required this.value, this.isLast = false});

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: isLast ? null : Border(bottom: BorderSide(color: tone.border)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: tone.textMuted),
            ),
          ),
          Text(
            value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              color: tone.text,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

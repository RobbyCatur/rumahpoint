import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/format.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../domain/entities/budget_result.dart';
import '../providers/budget_providers.dart';

class BudgetResultScreen extends ConsumerWidget {
  const BudgetResultScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final result = ref.watch(budgetControllerProvider).result;
    if (result == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Rekomendasi budget')),
        body: AppEmptyState(
          icon: Icons.payments_outlined,
          title: 'Belum ada rekomendasi',
          message:
              'Tentukan budget dan lokasi dulu untuk melihat pilihan '
              'yang masuk akal di rentang harga itu.',
          action: AppButton(
            label: 'Atur budget',
            onPressed: () => context.go('/budget'),
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Rekomendasi budget')),
      body: SafeArea(
        top: false,
        child: AppPage(
          children: [
            _BudgetHeader(result: result),
            if (result.peringatan != null) ...[
              const SizedBox(height: 14),
              AppNote(tone: AppNoteTone.warning, message: result.peringatan!),
            ],
            if (result.modeTepat && result.prediksi != null)
              _ExactSection(result: result, prediksi: result.prediksi!)
            else ...[
              SectionHeader(
                title: '${result.opsi.length} pilihan di sekitar budget',
                subtitle:
                    'Harga adalah estimasi model untuk spesifikasi di '
                    'tiap kartu, bukan harga listing.',
              ),
              for (var i = 0; i < result.opsi.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                _OptionCard(opsi: result.opsi[i]),
              ],
              if (result.opsi.length == 1) ...[
                const SizedBox(height: 12),
                AppNote(
                  tone: AppNoteTone.info,
                  icon: Icons.zoom_out_map_rounded,
                  title: 'Variasi harga terbatas',
                  message:
                      'Budget ini hanya masuk ke satu kombinasi ukuran '
                      'yang wajar di wilayah tersebut. Coba budget lain untuk '
                      'melihat pilihan yang lebih beragam.',
                ),
              ],
            ],
            if (result.profil.n > 0) ...[
              const SizedBox(height: 18),
              _ProfileNote(profil: result.profil, lokasi: result.lokasi),
            ],
            const SizedBox(height: 22),
            AppButton(
              label: 'Ubah budget & lokasi',
              variant: AppButtonVariant.outline,
              onPressed: () =>
                  context.canPop() ? context.pop() : context.go('/budget'),
            ),
            const SizedBox(height: 12),
            Text(
              'Perkiraan ini dihitung dari data properti di wilayah '
              'pilihanmu dan dapat dipakai sebagai patokan awal.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: AppTone.of(context).textMuted,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetHeader extends StatelessWidget {
  const _BudgetHeader({required this.result});

  final BudgetResult result;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          formatRupiah(result.budget),
          style: Theme.of(
            context,
          ).textTheme.headlineMedium?.copyWith(color: tone.text),
        ),
        const SizedBox(height: 4),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 340 ||
                MediaQuery.textScalerOf(context).scale(1) >= 1.5;
            final lokasi = Text(
              result.provinsi.isEmpty
                  ? result.lokasi
                  : '${result.lokasi}, ${result.provinsi}',
              style: Theme.of(
                context,
              ).textTheme.bodyMedium?.copyWith(color: tone.textMuted),
            );
            final badge = StatusBadge(
              label: result.modeTepat
                  ? 'Spesifikasi'
                  : '${result.opsi.length} pilihan',
              tone: StatusBadgeTone.neutral,
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.location_on_outlined,
                        size: 16,
                        color: tone.textMuted,
                      ),
                      const SizedBox(width: 4),
                      Expanded(child: lokasi),
                    ],
                  ),
                  const SizedBox(height: 8),
                  badge,
                ],
              );
            }

            return Row(
              children: [
                Icon(Icons.location_on_outlined, size: 16, color: tone.textMuted),
                const SizedBox(width: 4),
                Expanded(child: lokasi),
                badge,
              ],
            );
          },
        ),
        const SizedBox(height: 8),
        Text(
          result.modeTepat
              ? 'Harga untuk spesifikasi yang kamu isi, dibandingkan dengan '
                    'budget.'
              : 'Disusun dari nilai tipikal kota, lalu dihitung ulang oleh '
                    'model prediksi.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tone.textMuted, height: 1.5),
        ),
      ],
    );
  }
}

class _ExactSection extends StatelessWidget {
  const _ExactSection({required this.result, required this.prediksi});

  final BudgetResult result;
  final BudgetPrediction prediksi;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final posisiTone = prediksi.posisi == 'di_atas'
        ? AppNoteTone.warning
        : AppNoteTone.positive;
    final warna = prediksi.posisi == 'di_atas'
        ? tone.negative
        : prediksi.posisi == 'di_bawah'
        ? tone.positive
        : tone.text;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SectionHeader(
          title: 'Perkiraan harga',
          subtitle: 'Berdasarkan spesifikasi dan lokasi yang kamu isi.',
        ),
        AppCard(
          variant: AppCardVariant.highlight,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                formatRupiah(prediksi.estimasiHarga),
                style: Theme.of(context).textTheme.displaySmall?.copyWith(
                  color: tone.text,
                  fontSize: 30,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    prediksi.posisi == 'di_atas'
                        ? Icons.trending_up_rounded
                        : Icons.trending_down_rounded,
                    size: 18,
                    color: warna,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      '${prediksi.selisihString} '
                      '(${formatPersen(prediksi.selisihPersen.abs() / 100)})',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: warna,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              StatusBadge(
                label: prediksi.kategori.isEmpty
                    ? 'Estimasi'
                    : prediksi.kategori,
                tone: prediksi.kategori.toLowerCase() == 'murah'
                    ? StatusBadgeTone.positive
                    : StatusBadgeTone.negative,
              ),
              const SizedBox(height: 16),
              Divider(color: tone.tintBorder),
              const SizedBox(height: 14),
              _SpecGrid(spesifikasi: prediksi.spesifikasi),
            ],
          ),
        ),
        const SizedBox(height: 10),
        AppNote(
          tone: posisiTone,
          icon: prediksi.posisi == 'di_atas'
              ? Icons.info_outline_rounded
              : Icons.check_circle_outline_rounded,
          message:
              'Spesifikasi yang kamu isi dipakai dalam prediksi. '
              'Detail yang kosong diisi dengan nilai tipikal kota.',
        ),
        const SizedBox(height: 8),
        Text(
          'Keyakinan klasifikasi ${prediksi.kategori} '
          '${formatPersen(prediksi.confidence)}.',
          style: Theme.of(
            context,
          ).textTheme.bodySmall?.copyWith(color: tone.textMuted, height: 1.5),
        ),
      ],
    );
  }
}

class _OptionCard extends StatelessWidget {
  const _OptionCard({required this.opsi});

  final BudgetPrediction opsi;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final warna = opsi.posisi == 'di_atas'
        ? tone.negative
        : opsi.posisi == 'di_bawah'
        ? tone.positive
        : tone.text;
    final label = opsi.label ?? 'Pilihan';

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StatusBadge(
                label: label,
                tone: opsi.posisi == 'di_atas'
                    ? StatusBadgeTone.negative
                    : StatusBadgeTone.accent,
              ),
              Text(
                opsi.kategori.isEmpty ? '' : opsi.kategori,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: opsi.kategori.toLowerCase() == 'murah'
                      ? tone.positive
                      : tone.negative,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            formatRupiah(opsi.estimasiHarga),
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(color: tone.text),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                opsi.posisi == 'di_atas'
                    ? Icons.trending_up_rounded
                    : Icons.trending_down_rounded,
                size: 15,
                color: warna,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  '${opsi.selisihString} '
                  '(${formatPersen(opsi.selisihPersen.abs() / 100)})',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: warna,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(color: tone.border),
          const SizedBox(height: 10),
          _SpecGrid(spesifikasi: opsi.spesifikasi, ringkas: true),
        ],
      ),
    );
  }
}

class _SpecGrid extends StatelessWidget {
  const _SpecGrid({required this.spesifikasi, this.ringkas = false});

  final BudgetSpecification spesifikasi;
  final bool ringkas;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final items = <(String, String)>[
      ('Luas tanah', '${formatLuas(spesifikasi.luasM2)} m²'),
      ('Luas bangunan', '${formatLuas(spesifikasi.luasBangunan)} m²'),
      ('Kamar tidur', '${spesifikasi.jumlahKamar}'),
      ('Kamar mandi', '${spesifikasi.jumlahKamarMandi}'),
    ];

    if (ringkas) {
      return Text(
        items.map((item) => '${item.$1} ${item.$2}').join(' · '),
        style: Theme.of(
          context,
        ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
      );
    }

    return Wrap(
      spacing: 24,
      runSpacing: 12,
      children: [
        for (final item in items)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.$1,
                style: Theme.of(
                  context,
                ).textTheme.labelSmall?.copyWith(color: tone.textMuted),
              ),
              const SizedBox(height: 1),
              Text(
                item.$2,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  color: tone.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
      ],
    );
  }
}

class _ProfileNote extends StatelessWidget {
  const _ProfileNote({required this.profil, required this.lokasi});

  final BudgetProfile profil;
  final String lokasi;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final bagian = <String>[
      if (profil.medianLuasM2 != null)
        'LT ${formatLuas(profil.medianLuasM2!)} m²',
      if (profil.medianLuasBangunan != null)
        'LB ${formatLuas(profil.medianLuasBangunan!)} m²',
      if (profil.medianKamar != null) '${profil.medianKamar} kamar tidur',
      if (profil.medianKamarMandi != null)
        '${profil.medianKamarMandi} kamar mandi',
    ];

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: tone.surfaceAlt,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: tone.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Nilai tipikal $lokasi',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: tone.text),
          ),
          const SizedBox(height: 4),
          Text(
            '${bagian.join(' · ')}. Dihitung dari ${profil.n} baris data '
            'properti di wilayah ini.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textMuted, height: 1.5),
          ),
        ],
      ),
    );
  }
}

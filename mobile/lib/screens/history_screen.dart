import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/ui/app_widgets.dart';
import '../features/prediction/domain/entities/prediction.dart';
import '../features/prediction/presentation/providers/prediction_providers.dart';
import '../features/prediction/presentation/widgets/history_filter_dialog.dart';
import '../features/prediction/presentation/widgets/share_result_sheet.dart';
import '../features/tutorial/domain/tutorial_target.dart';
import '../features/tutorial/presentation/tutorial_anchors.dart';
import '../theme.dart';

class HistoryScreen extends ConsumerStatefulWidget {
  const HistoryScreen({super.key});

  @override
  ConsumerState<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends ConsumerState<HistoryScreen> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  HistoryFilter _filter = const HistoryFilter();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  static String _monthKey(DateTime d) => '${d.year}-${d.month}';

  List<String> _availableLocations(List<Prediction> history) {
    final set = <String>{};
    for (final p in history) {
      set.add(predictionLocationLabel(p));
    }
    return set.toList()..sort();
  }

  List<Prediction> _applyFilter(List<Prediction> history) {
    return history.reversed
        .where((p) => _filter.matches(p) && _filter.matchesQuery(p, _query))
        .toList();
  }

  List<({String key, DateTime month, List<Prediction> items})> _groupByMonth(
    List<Prediction> items,
  ) {
    final groups = <({String key, DateTime month, List<Prediction> items})>[];
    for (final p in items) {
      final key = _monthKey(p.createdAt);
      if (groups.isEmpty || groups.last.key != key) {
        groups.add((
          key: key,
          month: DateTime(p.createdAt.year, p.createdAt.month),
          items: [p],
        ));
      } else {
        groups.last.items.add(p);
      }
    }
    return groups;
  }

  Future<void> _openFilter(List<Prediction> history) async {
    final result = await showHistoryFilterDialog(
      context,
      initial: _filter,
      locations: _availableLocations(history),
    );
    if (result != null && mounted) {
      setState(() => _filter = result);
    }
  }

  void _resetFilter() {
    setState(() {
      _filter = const HistoryFilter();
      _query = '';
      _searchCtrl.clear();
    });
  }

  Future<void> _confirmClear() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Hapus semua riwayat?'),
        content: const Text(
          'Riwayat estimasi di perangkat ini akan dihapus permanen. '
          'Tindakan ini tidak bisa dibatalkan.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(
              foregroundColor: AppTone.of(context).negative,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await ref.read(predictionControllerProvider.notifier).clearHistory();
      if (mounted) _resetFilter();
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final anchors = ref.read(tutorialAnchorsProvider);
    final history = ref.watch(predictionControllerProvider).history;
    final items = _applyFilter(history);
    final groups = _groupByMonth(items);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Riwayat'),
        actions: [
          if (history.isNotEmpty)
            IconButton(
              onPressed: _confirmClear,
              icon: const Icon(Icons.delete_outline_rounded),
              tooltip: 'Hapus semua riwayat',
            ),
        ],
      ),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 560),
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: TextField(
                  key: anchors.keyFor(TutorialTarget.riwayatCari),
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  style: TextStyle(color: tone.text, fontSize: 14),
                  textInputAction: TextInputAction.search,
                  decoration: InputDecoration(
                    hintText: 'Cari lokasi',
                    hintStyle: TextStyle(color: tone.textMuted, fontSize: 14),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: tone.textMuted,
                    ),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                            tooltip: 'Hapus pencarian',
                            icon: Icon(
                              Icons.close_rounded,
                              color: tone.textMuted,
                              size: 18,
                            ),
                          ),
                    filled: true,
                    fillColor: tone.surfaceAlt,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.field),
                      borderSide: BorderSide.none,
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.field),
                      borderSide: BorderSide.none,
                    ),
                    focusedBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppRadius.field),
                      borderSide: BorderSide(color: tone.accent, width: 1.6),
                    ),
                  ),
                ),
              ),
              if (history.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 12, 20, 4),
                  child: Row(
                    children: [
                      Text(
                        '${items.length} dari ${history.length} estimasi',
                        style: TextStyle(fontSize: 12.5, color: tone.textMuted),
                      ),
                      const Spacer(),
                      OutlinedButton.icon(
                        key: anchors.keyFor(TutorialTarget.riwayatFilter),
                        onPressed: () => _openFilter(history),
                        icon: const Icon(Icons.tune_rounded, size: 17),
                        label: Text(
                          _filter.isEmpty
                              ? 'Filter'
                              : 'Filter (${_filter.activeCount})',
                        ),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: _filter.isEmpty
                              ? tone.textSoft
                              : tone.accent,
                          side: BorderSide(
                            color: _filter.isEmpty
                                ? tone.borderStrong
                                : tone.accent,
                          ),
                          minimumSize: const Size(0, 40),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                      ),
                    ],
                  ),
                ),
              Expanded(
                child: items.isEmpty
                    ? (history.isEmpty
                          ? AppEmptyState(
                              icon: Icons.receipt_long_outlined,
                              title: 'Belum ada estimasi',
                              message:
                                  'Hasil prediksi properti akan tersimpan '
                                  'di sini supaya mudah dibuka lagi.',
                              action: AppButton(
                                label: 'Mulai prediksi',
                                icon: Icons.arrow_forward_rounded,
                                variant: AppButtonVariant.outline,
                                onPressed: () => context.go('/prediksi'),
                              ),
                            )
                          : AppEmptyState(
                              icon: Icons.filter_alt_off_rounded,
                              title: 'Tidak ada yang cocok',
                              message:
                                  'Tidak ada riwayat yang sesuai dengan '
                                  'pencarian atau filter aktif.',
                              action: AppButton(
                                label: 'Atur ulang filter',
                                icon: Icons.refresh_rounded,
                                variant: AppButtonVariant.outline,
                                onPressed: _resetFilter,
                              ),
                            ))
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(20, 6, 20, 28),
                        itemCount: groups.length,
                        itemBuilder: (context, gi) {
                          final g = groups[gi];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: EdgeInsets.fromLTRB(
                                  4,
                                  gi == 0 ? 8 : 22,
                                  4,
                                  8,
                                ),
                                child: Text(
                                  formatBulanPenuh(g.month),
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w600,
                                    color: tone.textMuted,
                                  ),
                                ),
                              ),
                              for (var i = 0; i < g.items.length; i++) ...[
                                if (i > 0) const SizedBox(height: 8),
                                _HistoryCard(
                                  key: gi == 0 && i == 0
                                      ? anchors.keyFor(
                                          TutorialTarget.riwayatKartu,
                                        )
                                      : null,
                                  p: g.items[i],
                                ),
                              ],
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HistoryCard extends ConsumerWidget {
  const _HistoryCard({super.key, required this.p});

  final Prediction p;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = AppTone.of(context);
    final isMurah = p.kategori.toLowerCase() == 'murah';

    return AppCard(
      onTap: () {
        ref.read(predictionControllerProvider.notifier).select(p);
        context.push('/hasil');
      },
      semanticLabel: 'Buka estimasi ${predictionLocationLabel(p)}',
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: tone.surfaceAlt,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              p.dariBudget
                  ? Icons.payments_outlined
                  : Icons.home_work_outlined,
              color: tone.textSoft,
              size: 21,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  predictionLocationLabel(p),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: tone.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  p.dariBudget && p.budget != null
                      ? 'Dari budget ${formatRupiahRingkas(p.budget!)} · '
                            '${formatLuas(p.luasM2)} m² · ${p.jumlahKamar} KT'
                      : '${formatLuas(p.luasM2)} m² · ${p.jumlahKamar} KT · '
                            '${p.jumlahKamarMandi} KM',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12, color: tone.textMuted),
                ),
                const SizedBox(height: 4),
                Text(
                  formatRupiah(p.estimasiHarga),
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: tone.text,
                  ),
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              StatusBadge(
                label: p.kategori,
                tone: isMurah
                    ? StatusBadgeTone.positive
                    : StatusBadgeTone.negative,
              ),
              const SizedBox(height: 2),
              IconButton(
                onPressed: () => bagikanHasilPrediksi(
                  context: context,
                  ref: ref,
                  prediction: p,
                ),
                icon: const Icon(Icons.ios_share_rounded, size: 18),
                color: tone.textMuted,
                tooltip: 'Bagikan hasil',
                visualDensity: VisualDensity.compact,
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

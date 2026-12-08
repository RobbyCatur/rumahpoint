import 'package:flutter/material.dart';

import '../../../../core/format.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../domain/entities/prediction.dart';
import '../../domain/share_text.dart';

// Label lokasi dipakai bersama fitur bagikan, jadi sumbernya di domain.
export '../../domain/share_text.dart' show predictionLocationLabel;

/// Nilai filter riwayat. Semua field null berarti "tampilkan semua".
class HistoryFilter {
  const HistoryFilter({this.kategori, this.lokasi, this.tanggal});

  final String? kategori;
  final String? lokasi;
  final DateTimeRange? tanggal;

  int get activeCount =>
      (kategori == null ? 0 : 1) +
      (lokasi == null ? 0 : 1) +
      (tanggal == null ? 0 : 1);

  bool get isEmpty => activeCount == 0;

  bool matches(Prediction p) {
    if (kategori != null && p.kategori != kategori) return false;
    if (lokasi != null && predictionLocationLabel(p) != lokasi) return false;

    final range = tanggal;
    if (range != null) {
      final day = DateTime(
        p.createdAt.year,
        p.createdAt.month,
        p.createdAt.day,
      );
      final start = DateTime(
        range.start.year,
        range.start.month,
        range.start.day,
      );
      final end = DateTime(range.end.year, range.end.month, range.end.day);
      if (day.isBefore(start) || day.isAfter(end)) return false;
    }
    return true;
  }

  bool matchesQuery(Prediction p, String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return p.lokasi.toLowerCase().contains(q) ||
        p.provinsi.toLowerCase().contains(q);
  }
}

/// Tampilkan filter sebagai bottom sheet.
///
/// Mengembalikan filter baru saat "Terapkan" ditekan, atau null bila sheet
/// ditutup tanpa menerapkan.
Future<HistoryFilter?> showHistoryFilterDialog(
  BuildContext context, {
  required HistoryFilter initial,
  required List<String> locations,
}) {
  return showModalBottomSheet<HistoryFilter>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: AppTone.of(context).surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
    ),
    builder: (context) => _HistoryFilterSheet(
      initial: initial,
      locations: locations,
    ),
  );
}

class _HistoryFilterSheet extends StatefulWidget {
  const _HistoryFilterSheet({required this.initial, required this.locations});

  final HistoryFilter initial;
  final List<String> locations;

  @override
  State<_HistoryFilterSheet> createState() => _HistoryFilterSheetState();
}

class _HistoryFilterSheetState extends State<_HistoryFilterSheet> {
  late String? _kategori = widget.initial.kategori;

  late String? _lokasi = widget.locations.contains(widget.initial.lokasi)
      ? widget.initial.lokasi
      : null;

  late DateTimeRange? _tanggal = widget.initial.tanggal;

  void _reset() {
    setState(() {
      _kategori = null;
      _lokasi = null;
      _tanggal = null;
    });
  }

  void _apply() {
    Navigator.of(context).pop(
      HistoryFilter(kategori: _kategori, lokasi: _lokasi, tanggal: _tanggal),
    );
  }

  Future<void> _pickDateRange() async {
    final now = DateTime.now();
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime(2020),
      lastDate: DateTime(now.year + 1, 12, 31),
      initialDateRange: _tanggal,
      helpText: 'Pilih rentang tanggal',
      cancelText: 'Batal',
      confirmText: 'Pilih',
      saveText: 'Terapkan',
      fieldStartHintText: 'Dari',
      fieldEndHintText: 'Sampai',
      fieldStartLabelText: 'Tanggal mulai',
      fieldEndLabelText: 'Tanggal akhir',
    );
    if (picked != null && mounted) {
      setState(() => _tanggal = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.viewInsetsOf(context).bottom,
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: tone.borderStrong,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Filter riwayat',
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(color: tone.text),
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    tooltip: 'Tutup',
                    visualDensity: VisualDensity.compact,
                    icon: Icon(Icons.close_rounded, color: tone.textMuted),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              const AppFieldLabel(label: 'Kategori harga'),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in <String?>[null, 'Murah', 'Mahal'])
                    ChoiceChip(
                      label: Text(value ?? 'Semua'),
                      selected: _kategori == value,
                      onSelected: (_) => setState(() => _kategori = value),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              const AppFieldLabel(label: 'Lokasi'),
              InputDecorator(
                decoration: const InputDecoration(
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: _lokasi ?? '',
                    isExpanded: true,
                    isDense: true,
                    items: [
                      const DropdownMenuItem<String>(
                        value: '',
                        child: Text('Semua lokasi'),
                      ),
                      for (final l in widget.locations)
                        DropdownMenuItem<String>(
                          value: l,
                          child: Text(l, overflow: TextOverflow.ellipsis),
                        ),
                    ],
                    onChanged: (v) => setState(
                      () => _lokasi = (v == null || v.isEmpty) ? null : v,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              const AppFieldLabel(label: 'Tanggal'),
              InkWell(
                onTap: _pickDateRange,
                borderRadius: BorderRadius.circular(AppRadius.field),
                child: Container(
                  constraints: const BoxConstraints(minHeight: 52),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: tone.surfaceAlt,
                    borderRadius: BorderRadius.circular(AppRadius.field),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: tone.textMuted,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _tanggal == null
                              ? 'Semua tanggal'
                              : '${formatTanggal(_tanggal!.start)} sampai '
                                  '${formatTanggal(_tanggal!.end)}',
                          style: TextStyle(
                            fontSize: 14,
                            color: _tanggal == null ? tone.textMuted : tone.text,
                          ),
                        ),
                      ),
                      if (_tanggal != null)
                        IconButton(
                          onPressed: () => setState(() => _tanggal = null),
                          tooltip: 'Hapus tanggal',
                          visualDensity: VisualDensity.compact,
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: tone.textMuted,
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  TextButton(
                    onPressed: _reset,
                    child: const Text('Atur ulang'),
                  ),
                  const Spacer(),
                  FilledButton(
                    onPressed: _apply,
                    child: const Text('Terapkan'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

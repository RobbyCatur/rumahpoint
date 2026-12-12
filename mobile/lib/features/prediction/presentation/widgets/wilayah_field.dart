import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../data/services/wilayah_service.dart';
import '../../domain/entities/wilayah.dart';
import '../providers/prediction_providers.dart';

/// Ambil kab/kota tempat perangkat berada: poligon batas dulu, titik pusat
/// sebagai cadangan. `null` bila izin/GPS gagal.
Future<KabupatenKota?> deteksiWilayahSaatIni(WidgetRef ref) async {
  final pos = await ref.read(locationServiceProvider).currentPosition();
  if (pos == null) return null;
  final data = await ref.read(wilayahProvider.future);
  final batas = await ref.read(batasWilayahProvider.future);
  return WilayahService.locate(data, batas, pos.lat, pos.lng);
}

/// Bidang pemilihan wilayah yang dipakai Beranda dan Preferensi Profil:
/// label, tombol GPS, kotak pilih (bottom sheet provinsi → kab/kota),
/// dan catatan akurasi bila cakupan data latih wilayah belum cukup.
class WilayahField extends ConsumerStatefulWidget {
  const WilayahField({
    super.key,
    required this.value,
    required this.onChanged,
    this.label = 'Lokasi properti',
    this.showGpsButton = true,
    this.enabled = true,
    this.placeholder = 'Pilih kabupaten/kota',
  });

  final KabupatenKota? value;
  final ValueChanged<KabupatenKota> onChanged;
  final String label;
  final bool showGpsButton;

  /// `false` → pilihan manual dikunci (mis. saat prioritas GPS aktif).
  final bool enabled;
  final String placeholder;

  @override
  ConsumerState<WilayahField> createState() => _WilayahFieldState();
}

class _WilayahFieldState extends ConsumerState<WilayahField> {
  bool _mencariLokasi = false;

  Future<void> _detect() async {
    setState(() => _mencariLokasi = true);
    final hasil = await deteksiWilayahSaatIni(ref);
    if (!mounted) return;
    setState(() => _mencariLokasi = false);
    if (hasil == null) {
      showAppSnackBar(
        context,
        'Lokasi tidak dapat ditemukan. Aktifkan lokasi perangkat dan izin lokasi, atau '
        'pilih wilayah secara manual.',
        danger: true,
      );
      return;
    }
    widget.onChanged(hasil);
  }

  Future<void> _openPicker() async {
    final wilayah = await ref.read(wilayahProvider.future);
    if (!mounted) return;
    final hasil = await showModalBottomSheet<KabupatenKota>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => WilayahPickerSheet(data: wilayah, selected: widget.value),
    );
    if (hasil != null) widget.onChanged(hasil);
  }

  @override
  Widget build(BuildContext context) {
    final w = widget.value;
    final tone = AppTone.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: tone.textMuted,
              ),
            ),
            if (widget.showGpsButton)
              TextButton.icon(
                onPressed: _mencariLokasi ? null : _detect,
                style: TextButton.styleFrom(
                  foregroundColor: tone.link,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(44, 40),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                icon: _mencariLokasi
                    ? SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: tone.link,
                        ),
                      )
                    : const Icon(Icons.my_location_rounded, size: 16),
                label: const Text(
                  'Lokasi saat ini',
                  style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        Opacity(
          opacity: widget.enabled ? 1 : 0.6,
          child: InkWell(
            onTap: widget.enabled ? _openPicker : null,
            borderRadius: BorderRadius.circular(AppRadius.field),
            child: Container(
              constraints: const BoxConstraints(minHeight: 52),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: tone.surface,
                border: Border.all(color: tone.borderStrong),
                borderRadius: BorderRadius.circular(AppRadius.field),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 20,
                    color: tone.textMuted,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      w == null
                          ? widget.placeholder
                          : '${w.nama}, ${w.provinsi}',
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: w == null
                            ? FontWeight.w400
                            : FontWeight.w600,
                        color: w == null ? tone.textMuted : tone.text,
                      ),
                    ),
                  ),
                  if (widget.enabled)
                    Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: tone.textMuted,
                    ),
                ],
              ),
            ),
          ),
        ),
        if (w != null && !w.didukung) ...[
          const SizedBox(height: 10),
          const AppNote(
            message:
                'Data historis untuk wilayah ini masih terbatas, jadi '
                'estimasi bisa kurang akurat.',
            tone: AppNoteTone.warning,
          ),
        ],
      ],
    );
  }
}

/// Bottom sheet pemilih wilayah: pilih provinsi → pilih kab/kota.
/// Daftar dibatasi 5 item terlihat, dengan kolom pencarian.
class WilayahPickerSheet extends StatefulWidget {
  const WilayahPickerSheet({
    super.key,
    required this.data,
    required this.selected,
  });

  final List<Provinsi> data;
  final KabupatenKota? selected;

  @override
  State<WilayahPickerSheet> createState() => _WilayahPickerSheetState();
}

class _WilayahPickerSheetState extends State<WilayahPickerSheet> {
  Provinsi? _provinsi;
  String _query = '';
  final _searchCtrl = TextEditingController();

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final step2 = _provinsi != null;
    final items = step2
        ? widget.data
              .firstWhere((p) => p.nama == _provinsi!.nama)
              .kabupatenKota
              .where((k) => k.nama.toLowerCase().contains(_query.toLowerCase()))
              .toList()
        : widget.data
              .where((p) => p.nama.toLowerCase().contains(_query.toLowerCase()))
              .toList();

    return DraggableScrollableSheet(
      initialChildSize: 0.72,
      minChildSize: 0.5,
      maxChildSize: 0.92,
      builder: (context, scrollCtrl) {
        final tone = AppTone.of(context);
        return Material(
          color: tone.surface,
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(AppRadius.sheet),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: tone.borderStrong,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 10, 20, 0),
                child: Row(
                  children: [
                    if (step2)
                      IconButton(
                        onPressed: () => setState(() {
                          _provinsi = null;
                          _query = '';
                          _searchCtrl.clear();
                        }),
                        color: tone.textMuted,
                        icon: const Icon(Icons.arrow_back_rounded),
                        tooltip: 'Kembali ke daftar provinsi',
                      )
                    else
                      const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        step2 ? _provinsi!.nama : 'Pilih provinsi',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: tone.text,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                child: TextField(
                  controller: _searchCtrl,
                  style: TextStyle(color: tone.text, fontSize: 14),
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: step2 ? 'Cari kabupaten/kota' : 'Cari provinsi',
                    hintStyle: TextStyle(color: tone.textMuted, fontSize: 14),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      size: 20,
                      color: tone.textMuted,
                    ),
                    filled: true,
                    fillColor: tone.surfaceAlt,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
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
              Expanded(
                child: items.isEmpty
                    ? Center(
                        child: Text(
                          'Tidak ada wilayah yang cocok',
                          style: TextStyle(color: tone.textMuted),
                        ),
                      )
                    : ListView.builder(
                        controller: scrollCtrl,
                        // Tinggi item seragam → ~5 item terlihat penuh;
                        // sisanya digulir (tidak full ke bawah).
                        itemExtent: 65,
                        padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
                        itemCount: items.length,
                        itemBuilder: (context, i) {
                          if (!step2) {
                            final p = items[i] as Provinsi;
                            return Column(
                              children: [
                                ListTile(
                                  dense: true,
                                  title: Text(
                                    p.nama,
                                    style: TextStyle(
                                      color: tone.text,
                                      fontSize: 15,
                                    ),
                                  ),
                                  subtitle: Text(
                                    '${p.kabupatenKota.length} kab/kota',
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: tone.textMuted,
                                    ),
                                  ),
                                  trailing: Icon(
                                    Icons.chevron_right_rounded,
                                    color: tone.textMuted,
                                  ),
                                  onTap: () => setState(() {
                                    _provinsi = p;
                                    _query = '';
                                    _searchCtrl.clear();
                                  }),
                                ),
                                Divider(height: 1, color: tone.border),
                              ],
                            );
                          }
                          final k = items[i] as KabupatenKota;
                          final aktif =
                              widget.selected?.nama == k.nama &&
                              widget.selected?.provinsi == k.provinsi;
                          return Column(
                            children: [
                              ListTile(
                                dense: true,
                                title: Text(
                                  k.nama,
                                  style: TextStyle(
                                    color: tone.text,
                                    fontSize: 15,
                                    fontWeight: aktif
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                                trailing: aktif
                                    ? Icon(
                                        Icons.check_rounded,
                                        size: 20,
                                        color: tone.accent,
                                      )
                                    : k.didukung
                                    ? null
                                    : Tooltip(
                                        message:
                                            'Data historis wilayah ini masih terbatas',
                                        child: Icon(
                                          Icons.info_outline_rounded,
                                          size: 17,
                                          color: tone.textMuted,
                                        ),
                                      ),
                                onTap: () => Navigator.pop(context, k),
                              ),
                              Divider(height: 1, color: tone.border),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }
}

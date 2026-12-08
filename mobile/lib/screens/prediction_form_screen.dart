import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/format.dart';
import '../core/ui/app_widgets.dart';
import '../features/prediction/domain/entities/wilayah.dart';
import '../features/prediction/presentation/providers/prediction_providers.dart';
import '../features/prediction/presentation/widgets/wilayah_field.dart';
import '../features/user/presentation/providers/user_providers.dart';
import '../theme.dart';

/// Usia bangunan yang dikirim ke model untuk tiap pilihan kondisi.
const kondisiUsia = {'Baru': 0, 'Bekas': 10};

class PredictionFormScreen extends ConsumerStatefulWidget {
  const PredictionFormScreen({super.key});

  @override
  ConsumerState<PredictionFormScreen> createState() =>
      _PredictionFormScreenState();
}

class _PredictionFormScreenState extends ConsumerState<PredictionFormScreen> {
  KabupatenKota? _wilayah;
  bool _mencariGps = false;
  double _luasTanah = 120;
  double _luasBangunan = 98;
  int _kamar = 3;
  int _kamarMandi = 2;
  String _kondisi = 'Baru';

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final d = await ref.read(predictionControllerProvider.notifier).loadDraft();
    if (!mounted) return;
    if (d != null) {
      setState(() {
        _luasTanah = _clampDouble(d['lt'], 20, 500, _luasTanah);
        _luasBangunan = _clampDouble(d['lb'], 20, 500, _luasBangunan);
        _kamar = _clampInt(d['kamar'], 1, 10, _kamar);
        _kamarMandi = _clampInt(d['kamarMandi'], 1, 10, _kamarMandi);
        final kondisi = d['kondisi']?.toString();
        if (kondisiUsia.containsKey(kondisi)) _kondisi = kondisi!;
      });
    }
    await _isiWilayahDefault();
  }

  Future<void> _isiWilayahDefault() async {
    if (ref.read(gpsPriorityProvider)) return _pakaiGps();
    final preferensi = await _bacaPreferensi();
    if (preferensi != null) {
      if (mounted) _update(() => _wilayah = preferensi);
      return;
    }
    await _pakaiGps();
  }

  Future<KabupatenKota?> _bacaPreferensi() async {
    await ref.read(wilayahPreferenceProvider.notifier).siap;
    return ref.read(wilayahPreferenceProvider);
  }

  Future<void> _pakaiGps() async {
    if (_mencariGps) return;
    _mencariGps = true;
    final hasil = await deteksiWilayahSaatIni(ref);
    _mencariGps = false;
    if (hasil != null && mounted) _update(() => _wilayah = hasil);
  }

  Future<void> _pakaiPreferensi() async {
    final preferensi = await _bacaPreferensi();
    if (preferensi != null && mounted) _update(() => _wilayah = preferensi);
  }

  static double _clampDouble(dynamic v, double min, double max, double fb) {
    final x = (v as num?)?.toDouble();
    return x == null ? fb : x.clamp(min, max);
  }

  static int _clampInt(dynamic v, int min, int max, int fb) {
    final x = (v as num?)?.toInt();
    return x == null ? fb : x.clamp(min, max);
  }

  Future<void> _saveDraft() async {
    await ref.read(predictionControllerProvider.notifier).saveDraft({
      'lt': _luasTanah,
      'lb': _luasBangunan,
      'kamar': _kamar,
      'kamarMandi': _kamarMandi,
      'kondisi': _kondisi,
    });
  }

  void _update(void Function() fn) {
    setState(fn);
    _saveDraft();
  }

  Future<void> _submit() async {
    final w = _wilayah;
    if (w == null) {
      showAppSnackBar(context, 'Pilih lokasi properti terlebih dahulu.');
      return;
    }
    final ctrl = ref.read(predictionControllerProvider.notifier);
    await ctrl.predict(
      luasM2: _luasTanah,
      luasBangunan: _luasBangunan,
      jumlahKamar: _kamar,
      jumlahKamarMandi: _kamarMandi,
      usiaBangunan: kondisiUsia[_kondisi]!,
      kondisi: _kondisi,
      lokasi: w.nama,
      provinsi: w.provinsi,
      lokasiDidukung: w.didukung,
    );
    if (mounted && ref.read(predictionControllerProvider).current != null) {
      context.push('/hasil');
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(predictionControllerProvider);
    final tone = AppTone.of(context);

    ref.listen<KabupatenKota?>(wilayahPreferenceProvider, (previous, next) {
      if (next == null || next == previous) return;
      if (ref.read(gpsPriorityProvider)) return;
      _update(() => _wilayah = next);
    });

    ref.listen<bool>(gpsPriorityProvider, (previous, next) {
      if (previous == next) return;
      if (next) {
        _pakaiGps();
      } else {
        _pakaiPreferensi();
      }
    });

    return Scaffold(
      appBar: AppBar(title: const Text('Prediksi harga')),
      body: SafeArea(
        top: false,
        child: AppPage(
          children: [
            Text(
              'Isi data properti',
              style: Theme.of(context)
                  .textTheme
                  .headlineSmall
                  ?.copyWith(color: tone.text),
            ),
            const SizedBox(height: 6),
            Text(
              'Semakin lengkap datanya, semakin dekat estimasi model dengan '
              'harga rumah sebenarnya. Kolom boleh diubah kapan saja.',
              style: Theme.of(context)
                  .textTheme
                  .bodyMedium
                  ?.copyWith(color: tone.textMuted, height: 1.55),
            ),
            const SizedBox(height: 20),
            WilayahField(
              label: 'Lokasi properti',
              value: _wilayah,
              onChanged: (v) => _update(() => _wilayah = v),
            ),
            const SectionHeader(
              title: 'Detail properti',
              subtitle: 'Ukuran dan jumlah ruang yang kamu ketahui.',
              topSpace: AppSpace.xl,
            ),
            AppCard(
              child: Column(
                children: [
                  _AreaField(
                    label: 'Luas tanah',
                    value: _luasTanah,
                    min: 20,
                    max: 500,
                    onChanged: (v) => _update(() => _luasTanah = v),
                  ),
                  const SizedBox(height: 18),
                  _AreaField(
                    label: 'Luas bangunan',
                    value: _luasBangunan,
                    min: 20,
                    max: 500,
                    onChanged: (v) => _update(() => _luasBangunan = v),
                  ),
                  const SizedBox(height: 18),
                  const Divider(),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: _CountField(
                          label: 'Kamar tidur',
                          value: _kamar,
                          min: 1,
                          max: 10,
                          onChanged: (v) => _update(() => _kamar = v),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _CountField(
                          label: 'Kamar mandi',
                          value: _kamarMandi,
                          min: 1,
                          max: 10,
                          onChanged: (v) => _update(() => _kamarMandi = v),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SectionHeader(
              title: 'Kondisi bangunan',
              subtitle: 'Pilih yang paling mendekati keadaan rumah.',
              topSpace: AppSpace.xl,
            ),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(
                  value: 'Baru',
                  icon: Icon(Icons.auto_awesome_outlined, size: 17),
                  label: Text('Baru'),
                ),
                ButtonSegment(
                  value: 'Bekas',
                  icon: Icon(Icons.home_outlined, size: 17),
                  label: Text('Bekas'),
                ),
              ],
              selected: {_kondisi},
              onSelectionChanged: (selection) =>
                  _update(() => _kondisi = selection.first),
            ),
            const SizedBox(height: 8),
            Text(
              _kondisi == 'Baru'
                  ? 'Rumah baru atau belum pernah dihuni.'
                  : 'Rumah yang sudah pernah dihuni.',
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: tone.textMuted),
            ),
            if (state.error != null) ...[
              const SizedBox(height: 18),
              AppNote(
                tone: AppNoteTone.danger,
                icon: Icons.error_outline_rounded,
                title: 'Estimasi gagal dibuat',
                message: state.error!,
              ),
            ],
            const SizedBox(height: 24),
            AppButton(
              label: state.loading ? 'Menghitung estimasi...' : 'Hitung estimasi',
              icon: state.loading ? null : Icons.calculate_outlined,
              loading: state.loading,
              onPressed: _submit,
            ),
            const SizedBox(height: 14),
            Text(
              'Hasil adalah estimasi statistik dari data properti, bukan '
              'penilaian resmi atau jaminan harga jual.',
              textAlign: TextAlign.center,
              style: Theme.of(context)
                  .textTheme
                  .bodySmall
                  ?.copyWith(color: tone.textMuted, height: 1.5),
            ),
          ],
        ),
      ),
    );
  }
}

/// Slider + input angka manual: slider untuk cepat, keyboard untuk presisi
/// (mendukung nilai desimal seperti 120,5).
class _AreaField extends StatefulWidget {
  const _AreaField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final double value;
  final double min;
  final double max;
  final ValueChanged<double> onChanged;

  @override
  State<_AreaField> createState() => _AreaFieldState();
}

class _AreaFieldState extends State<_AreaField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: formatLuas(widget.value));
    _focus = FocusNode()
      ..addListener(() {
        if (!_focus.hasFocus) _resetText();
      });
  }

  @override
  void didUpdateWidget(covariant _AreaField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) _resetText();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _resetText() {
    final s = formatLuas(widget.value);
    if (_ctrl.text != s) _ctrl.text = s;
  }

  void _commit(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (v == null) return;
    final clamped = v.clamp(widget.min, widget.max);
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: AppFieldLabel(label: widget.label),
            ),
            SizedBox(
              width: 112,
              child: TextField(
                controller: _ctrl,
                focusNode: _focus,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                textAlign: TextAlign.right,
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: tone.text,
                ),
                onChanged: _commit,
                onSubmitted: (raw) {
                  _commit(raw);
                  _focus.unfocus();
                },
                decoration: const InputDecoration(
                  isDense: true,
                  suffixText: 'm²',
                  contentPadding:
                      EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                ),
              ),
            ),
          ],
        ),
        Slider(
          value: widget.value,
          min: widget.min,
          max: widget.max,
          onChanged: (v) => widget.onChanged(v.roundToDouble()),
        ),
      ],
    );
  }
}

class _CountField extends StatefulWidget {
  const _CountField({
    required this.label,
    required this.value,
    required this.min,
    required this.max,
    required this.onChanged,
  });

  final String label;
  final int value;
  final int min;
  final int max;
  final ValueChanged<int> onChanged;

  @override
  State<_CountField> createState() => _CountFieldState();
}

class _CountFieldState extends State<_CountField> {
  late final TextEditingController _ctrl;
  late final FocusNode _focus;

  @override
  void initState() {
    super.initState();
    _ctrl = TextEditingController(text: '${widget.value}');
    _focus = FocusNode()
      ..addListener(() {
        if (!_focus.hasFocus) _resetText();
      });
  }

  @override
  void didUpdateWidget(covariant _CountField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.value != widget.value && !_focus.hasFocus) _resetText();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _resetText() {
    final s = '${widget.value}';
    if (_ctrl.text != s) _ctrl.text = s;
  }

  void _commit(String raw) {
    final v = int.tryParse(raw.trim());
    if (v == null) return;
    final clamped = v.clamp(widget.min, widget.max);
    if (clamped != widget.value) widget.onChanged(clamped);
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label: widget.label),
        Container(
          decoration: BoxDecoration(
            color: tone.surfaceAlt,
            border: Border.all(color: tone.border),
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
          child: Row(
            children: [
              _StepButton(
                icon: Icons.remove_rounded,
                onPressed: widget.value > widget.min
                    ? () => widget.onChanged(widget.value - 1)
                    : null,
              ),
              Expanded(
                child: TextField(
                  controller: _ctrl,
                  focusNode: _focus,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: tone.text,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  onChanged: _commit,
                  onSubmitted: (raw) {
                    _commit(raw);
                    _focus.unfocus();
                  },
                  decoration: const InputDecoration(
                    isDense: true,
                    filled: false,
                    border: InputBorder.none,
                    enabledBorder: InputBorder.none,
                    focusedBorder: InputBorder.none,
                    contentPadding: EdgeInsets.symmetric(vertical: 12),
                  ),
                ),
              ),
              _StepButton(
                icon: Icons.add_rounded,
                onPressed: widget.value < widget.max
                    ? () => widget.onChanged(widget.value + 1)
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _StepButton extends StatelessWidget {
  const _StepButton({required this.icon, required this.onPressed});

  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return InkWell(
      onTap: onPressed,
      borderRadius: BorderRadius.circular(11),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(
          icon,
          size: 18,
          color: onPressed != null
              ? tone.text
              : tone.textMuted.withValues(alpha: 0.4),
        ),
      ),
    );
  }
}

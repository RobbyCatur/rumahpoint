import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../prediction/domain/entities/wilayah.dart';
import '../../../prediction/presentation/providers/prediction_providers.dart';
import '../../../prediction/presentation/widgets/wilayah_field.dart';
import '../../../../theme.dart';
import '../providers/budget_providers.dart';

class BudgetFormScreen extends ConsumerStatefulWidget {
  const BudgetFormScreen({super.key});

  @override
  ConsumerState<BudgetFormScreen> createState() => _BudgetFormScreenState();
}

class _BudgetFormScreenState extends ConsumerState<BudgetFormScreen> {
  final _formKey = GlobalKey<FormState>();
  final _budgetCtrl = TextEditingController();
  final _luasCtrl = TextEditingController();
  final _bangunanCtrl = TextEditingController();
  final _kamarCtrl = TextEditingController();
  final _kamarMandiCtrl = TextEditingController();

  int _budget = 0;
  KabupatenKota? _wilayah;
  bool _detailTerbuka = false;

  @override
  void initState() {
    super.initState();
    Future.microtask(_isiPreferensi);
  }

  Future<void> _isiPreferensi() async {
    await ref.read(wilayahPreferenceProvider.notifier).siap;
    final pref = ref.read(wilayahPreferenceProvider);
    if (pref != null && mounted) setState(() => _wilayah = pref);
  }

  @override
  void dispose() {
    _budgetCtrl.dispose();
    _luasCtrl.dispose();
    _bangunanCtrl.dispose();
    _kamarCtrl.dispose();
    _kamarMandiCtrl.dispose();
    super.dispose();
  }

  static String _ribuan(String digits) {
    final buffer = StringBuffer();
    for (var i = 0; i < digits.length; i++) {
      buffer.write(digits[i]);
      final remaining = digits.length - i - 1;
      if (remaining > 0 && remaining % 3 == 0) buffer.write('.');
    }
    return buffer.toString();
  }

  void _setBudget(int value) {
    _budget = value;
    final teks = value <= 0 ? '' : _ribuan('$value');
    _budgetCtrl.value = TextEditingValue(
      text: teks,
      selection: TextSelection.collapsed(offset: teks.length),
    );
    setState(() {});
  }

  void _ubahBudget(String raw) {
    final digits = raw.replaceAll(RegExp(r'[^0-9]'), '');
    final terbatas = digits.length > 15 ? digits.substring(0, 15) : digits;
    final nilai = terbatas.isEmpty ? 0 : int.parse(terbatas);
    _budget = nilai;
    final teks = terbatas.isEmpty ? '' : _ribuan(terbatas);
    if (teks != raw) {
      _budgetCtrl.value = TextEditingValue(
        text: teks,
        selection: TextSelection.collapsed(offset: teks.length),
      );
    }
    setState(() {});
  }

  double? _angka(TextEditingController ctrl) {
    final raw = ctrl.text.trim().replaceAll(',', '.');
    if (raw.isEmpty) return null;
    return double.parse(raw);
  }

  Future<void> _cari() async {
    if (!_formKey.currentState!.validate()) return;
    if (_wilayah == null) {
      showAppSnackBar(context, 'Pilih lokasi yang ingin dicari.');
      return;
    }

    final luas = _angka(_luasCtrl);
    final bangunan = _angka(_bangunanCtrl);
    final kamar = _angka(_kamarCtrl);
    final kamarMandi = _angka(_kamarMandiCtrl);

    await ref
        .read(budgetControllerProvider.notifier)
        .cari(
          budget: _budget,
          lokasi: _wilayah!.nama,
          luasM2: luas,
          luasBangunan: bangunan,
          jumlahKamar: kamar?.toInt(),
          jumlahKamarMandi: kamarMandi?.toInt(),
        );
    if (!mounted) return;
    final state = ref.read(budgetControllerProvider);
    if (state.result != null) {
      context.push('/hasil-budget');
    } else if (state.error != null) {
      showAppSnackBar(context, state.error!, danger: true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final state = ref.watch(budgetControllerProvider);
    final adaDetail =
        _luasCtrl.text.trim().isNotEmpty ||
        _bangunanCtrl.text.trim().isNotEmpty ||
        _kamarCtrl.text.trim().isNotEmpty ||
        _kamarMandiCtrl.text.trim().isNotEmpty;

    return Scaffold(
      appBar: AppBar(title: const Text('Cari dari budget')),
      body: SafeArea(
        top: false,
        child: Form(
          key: _formKey,
          child: AppPage(
            children: [
              Text(
                'Mulai dari budgetmu',
                style: Theme.of(
                  context,
                ).textTheme.headlineSmall?.copyWith(color: tone.text),
              ),
              const SizedBox(height: 6),
              Text(
                'Tentukan batas harga dan lokasi. RumahPoint menyusun '
                'spesifikasi rumah yang masuk akal di rentang itu.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: tone.textMuted,
                  height: 1.55,
                ),
              ),
              const SizedBox(height: 22),
              AppFieldLabel(label: 'Budget'),
              TextFormField(
                controller: _budgetCtrl,
                validator: (_) =>
                    _budget > 0 ? null : 'Isi budget lebih dari nol.',
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                onChanged: _ubahBudget,
                style: TextStyle(
                  color: tone.text,
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.5,
                ),
                decoration: InputDecoration(
                  prefixText: 'Rp ',
                  prefixStyle: TextStyle(
                    color: tone.textMuted,
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                  ),
                  hintText: '500.000.000',
                  hintStyle: TextStyle(
                    color: tone.textMuted.withValues(alpha: 0.7),
                    fontSize: 24,
                    fontWeight: FontWeight.w700,
                  ),
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 18,
                  ),
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final nilai in const [
                    300000000,
                    500000000,
                    750000000,
                    1000000000,
                    2000000000,
                  ])
                    ChoiceChip(
                      label: Text(_chipLabel(nilai)),
                      selected: _budget == nilai,
                      onSelected: (_) => _setBudget(nilai),
                    ),
                ],
              ),
              const SizedBox(height: 22),
              WilayahField(
                label: 'Lokasi yang dicari',
                value: _wilayah,
                onChanged: (v) => setState(() => _wilayah = v),
              ),
              const SizedBox(height: 18),
              AppNote(
                tone: AppNoteTone.info,
                icon: Icons.storefront_outlined,
                title: 'Perkiraan spesifikasi rumah',
                message:
                    'Rekomendasi dihitung dari model harga dan data '
                    'properti di wilayah pilihanmu.',
              ),
              const SizedBox(height: 18),
              Container(
                decoration: BoxDecoration(
                  color: tone.surface,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: tone.border),
                ),
                clipBehavior: Clip.antiAlias,
                child: Theme(
                  data: Theme.of(
                    context,
                  ).copyWith(dividerColor: Colors.transparent),
                  child: ExpansionTile(
                    maintainState: true,
                    initiallyExpanded: _detailTerbuka,
                    onExpansionChanged: (v) =>
                        setState(() => _detailTerbuka = v),
                    tilePadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 2,
                    ),
                    title: Text(
                      'Punya detail properti?',
                      style: Theme.of(
                        context,
                      ).textTheme.titleSmall?.copyWith(color: tone.text),
                    ),
                    subtitle: Text(
                      'Opsional. Isi salah satu untuk melihat perkiraan harga '
                      'dan selisihnya terhadap budget.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: tone.textMuted,
                        height: 1.45,
                      ),
                    ),
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                        child: Column(
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                final scaledWidth =
                                    constraints.maxWidth /
                                    MediaQuery.textScalerOf(context).scale(1);
                                final width = scaledWidth >= 300
                                    ? (constraints.maxWidth - 12) / 2
                                    : constraints.maxWidth;
                                return Wrap(
                                  spacing: 12,
                                  runSpacing: 14,
                                  children: [
                                    SizedBox(
                                      width: width,
                                      child: _OptionalField(
                                        controller: _luasCtrl,
                                        label: 'Luas tanah',
                                        suffix: 'm²',
                                        desimal: true,
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: _OptionalField(
                                        controller: _bangunanCtrl,
                                        label: 'Luas bangunan',
                                        suffix: 'm²',
                                        desimal: true,
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: _OptionalField(
                                        controller: _kamarCtrl,
                                        label: 'Kamar tidur',
                                        suffix: 'ruang',
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                    SizedBox(
                                      width: width,
                                      child: _OptionalField(
                                        controller: _kamarMandiCtrl,
                                        label: 'Kamar mandi',
                                        suffix: 'ruang',
                                        onChanged: (_) => setState(() {}),
                                      ),
                                    ),
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: 12),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 16,
                                  color: tone.textMuted,
                                ),
                                const SizedBox(width: 6),
                                Expanded(
                                  child: Text(
                                    adaDetail
                                        ? 'Detail yang kosong memakai nilai '
                                              'tipikal kota. Input yang kamu isi '
                                              'dipakai untuk menghitung harga.'
                                        : 'Tanpa detail, kamu mendapat hingga '
                                              'tiga pilihan di sekitar budget.',
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(color: tone.textMuted),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (state.error != null) ...[
                const SizedBox(height: 16),
                AppNote(
                  tone: AppNoteTone.danger,
                  icon: Icons.error_outline_rounded,
                  title: 'Rekomendasi gagal dibuat',
                  message: state.error!,
                ),
              ],
              const SizedBox(height: 22),
              AppButton(
                label: state.loading
                    ? 'Menyusun pilihan...'
                    : 'Cari rekomendasi',
                icon: Icons.search_rounded,
                loading: state.loading,
                onPressed: _cari,
              ),
              const SizedBox(height: 12),
              Text(
                'Harga dan spesifikasi merupakan estimasi model untuk '
                'membantu membandingkan kebutuhan dengan budget.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: tone.textMuted,
                  height: 1.5,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static String _chipLabel(int nilai) {
    if (nilai >= 1000000000) {
      final miliar = nilai / 1000000000;
      final teks = miliar == miliar.roundToDouble()
          ? '${miliar.round()}'
          : miliar.toStringAsFixed(1).replaceAll('.', ',');
      return 'Rp $teks M';
    }
    return 'Rp ${nilai ~/ 1000000} jt';
  }
}

class _OptionalField extends StatelessWidget {
  const _OptionalField({
    required this.controller,
    required this.label,
    required this.suffix,
    required this.onChanged,
    this.desimal = false,
  });

  final TextEditingController controller;
  final String label;
  final String suffix;
  final ValueChanged<String> onChanged;
  final bool desimal;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AppFieldLabel(label: label),
        TextFormField(
          controller: controller,
          validator: (raw) {
            if (raw == null || raw.trim().isEmpty) return null;
            final value = double.tryParse(raw.trim().replaceAll(',', '.'));
            if (value == null || !value.isFinite || value <= 0) {
              return 'Isi angka lebih dari nol.';
            }
            if (!desimal && value != value.truncateToDouble()) {
              return 'Isi jumlah bulat.';
            }
            return null;
          },
          keyboardType: TextInputType.numberWithOptions(decimal: desimal),
          inputFormatters: [
            if (desimal)
              FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]'))
            else
              FilteringTextInputFormatter.digitsOnly,
          ],
          onChanged: onChanged,
          decoration: InputDecoration(
            hintText: 'Kosongkan',
            isDense: true,
            suffixText: suffix,
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 12,
            ),
          ),
        ),
      ],
    );
  }
}

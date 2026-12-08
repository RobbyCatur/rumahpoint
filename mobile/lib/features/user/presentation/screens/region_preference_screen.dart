import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../../prediction/domain/entities/wilayah.dart';
import '../../../prediction/presentation/providers/prediction_providers.dart';
import '../../../prediction/presentation/widgets/wilayah_field.dart';
import '../providers/user_providers.dart';

class RegionPreferenceScreen extends ConsumerStatefulWidget {
  const RegionPreferenceScreen({super.key});

  @override
  ConsumerState<RegionPreferenceScreen> createState() =>
      _RegionPreferenceScreenState();
}

class _RegionPreferenceScreenState extends ConsumerState<RegionPreferenceScreen> {
  KabupatenKota? _wilayah;
  bool _mencariGps = false;
  bool _menyimpan = false;

  Future<void> _deteksiGps() async {
    if (_mencariGps) return;
    setState(() => _mencariGps = true);
    final hasil = await deteksiWilayahSaatIni(ref);
    if (!mounted) return;
    setState(() {
      _wilayah = hasil ?? _wilayah;
      _mencariGps = false;
    });
    if (hasil == null) {
      showAppSnackBar(
        context,
        'Lokasi perangkat tidak terdeteksi. Pilih wilayah secara manual.',
        danger: true,
      );
    }
  }

  Future<void> _simpan(KabupatenKota? wilayah) async {
    if (_menyimpan) return;
    if (wilayah == null) {
      showAppSnackBar(
        context,
        'Pilih wilayah lebih dulu.',
        danger: true,
      );
      return;
    }
    setState(() => _menyimpan = true);
    await ref.read(wilayahPreferenceProvider.notifier).simpan(wilayah);
    if (!mounted) return;
    setState(() => _menyimpan = false);
    showAppSnackBar(context, 'Wilayah default tersimpan.');
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final isGpsActive = ref.watch(gpsPriorityProvider);
    final tersimpan = ref.watch(wilayahPreferenceProvider);
    final tampil = isGpsActive ? _wilayah : (_wilayah ?? tersimpan);

    ref.listen<bool>(gpsPriorityProvider, (previous, next) {
      if (next) {
        _deteksiGps();
      } else {
        setState(() => _wilayah = null);
      }
    });

    if (isGpsActive && tampil == null && !_mencariGps) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _deteksiGps());
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Wilayah default')),
      body: AppPage(
        children: [
          const SizedBox(height: 4),
          AppNote(
            title: isGpsActive ? 'Lokasi GPS aktif' : null,
            message: isGpsActive
                ? (tampil != null
                    ? 'Wilayah mengikuti lokasi perangkat: ${tampil.nama}, '
                        '${tampil.provinsi}. Matikan prioritas GPS di '
                        'Pengaturan untuk memilih manual.'
                    : 'Sedang mendeteksi lokasi perangkat.')
                : 'Wilayah ini dipakai sebagai pilihan awal saat kamu membuka '
                    'form prediksi. Kamu tetap bisa menggantinya per prediksi.',
            icon: isGpsActive
                ? Icons.my_location_rounded
                : Icons.info_outline_rounded,
          ),
          const SizedBox(height: 20),
          WilayahField(
            label: 'Kabupaten/kota',
            value: tampil,
            showGpsButton: !isGpsActive,
            enabled: !isGpsActive,
            placeholder: 'Pilih kabupaten/kota',
            onChanged: (v) => setState(() => _wilayah = v),
          ),
          const SizedBox(height: 28),
          AppButton(
            label: 'Simpan wilayah default',
            loading: _menyimpan,
            onPressed: _menyimpan ? null : () => _simpan(tampil),
          ),
          const SizedBox(height: 12),
          Text(
            'Preferensi disimpan di perangkat ini, bukan di server.',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11.5,
              color: AppTone.of(context).textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

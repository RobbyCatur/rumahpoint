import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../providers/theme_provider.dart';
import '../../../../theme.dart';
import '../../../prediction/presentation/providers/prediction_providers.dart';
import '../providers/user_providers.dart';
import 'region_preference_screen.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = AppTone.of(context);
    final mode = ref.watch(themeModeProvider);
    final gps = ref.watch(gpsPriorityProvider);
    final wilayah = ref.watch(wilayahPreferenceProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: AppPage(
        children: [
          const SizedBox(height: 4),
          Text(
            'Tampilan',
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(Icons.contrast_rounded,
                            size: 20, color: tone.textMuted),
                        const SizedBox(width: 14),
                        Text(
                          'Tema aplikasi',
                          style: Theme.of(context)
                              .textTheme
                              .titleSmall
                              ?.copyWith(
                                color: tone.text,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Ikuti pengaturan perangkat, atau pilih terang dan '
                      'gelap secara tetap.',
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: tone.textMuted),
                    ),
                    const SizedBox(height: 12),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<ThemeMode>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: ThemeMode.system,
                            label: Text('Sistem'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.light,
                            label: Text('Terang'),
                          ),
                          ButtonSegment(
                            value: ThemeMode.dark,
                            label: Text('Gelap'),
                          ),
                        ],
                        selected: {mode},
                        onSelectionChanged: (value) => ref
                            .read(themeModeProvider.notifier)
                            .setMode(value.first),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Lokasi',
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              AppSwitchRow(
                icon: Icons.my_location_rounded,
                label: 'Prioritaskan lokasi GPS',
                description: 'Form prediksi langsung memakai lokasi perangkat '
                    'saat dibuka.',
                value: gps,
                onChanged: (value) =>
                    ref.read(gpsPriorityProvider.notifier).state = value,
              ),
              AppMenuRow(
                icon: Icons.location_city_outlined,
                label: 'Wilayah default',
                description: wilayah == null
                    ? 'Belum diatur'
                    : '${wilayah.nama}, ${wilayah.provinsi}',
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const RegionPreferenceScreen(),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Tentang',
            style: Theme.of(context)
                .textTheme
                .labelMedium
                ?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              AppMenuRow(
                icon: Icons.info_outline_rounded,
                label: 'Tentang RumahPoint',
                description: 'Versi 1.0.0',
                onTap: () => _tentang(context),
              ),
            ],
          ),
          const SizedBox(height: 24),
          Text(
            'RumahPoint dibuat untuk PBL Teknologi Informasi Politeknik '
            'Negeri Malang.',
            style: TextStyle(
              fontSize: 11.5,
              color: tone.textMuted,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  void _tentang(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('RumahPoint'),
        content: const Text(
          'Aplikasi estimasi harga properti dan rekomendasi berbasis budget. '
          'Prediksi memakai model Random Forest yang dilatih pada data properti '
          'Indonesia.\n\nVersi 1.0.0\nPBL Teknologi Informasi, Politeknik '
          'Negeri Malang.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}

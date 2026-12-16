import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/app_cache_service.dart';
import '../../../../core/ui/app_widgets.dart';
import '../../../../providers/theme_provider.dart';
import '../../../../theme.dart';
import '../providers/user_providers.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  bool _clearingCache = false;

  Future<void> _confirmClearCache() async {
    if (_clearingCache) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus cache?'),
        content: const Text(
          'Data sementara gambar, wilayah, dan isian formulir yang belum '
          'dihitung akan dibersihkan. Sesi masuk, riwayat, dan pengaturan akun '
          'tetap aman.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: TextButton.styleFrom(
              foregroundColor: AppTone.of(dialogContext).negative,
            ),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted || _clearingCache) return;

    setState(() => _clearingCache = true);
    var berhasil = false;
    try {
      await ref.read(appCacheServiceProvider).clearCache();
      berhasil = true;
    } catch (_) {
      berhasil = false;
    } finally {
      if (mounted) setState(() => _clearingCache = false);
    }
    if (!mounted) return;
    showAppSnackBar(
      context,
      berhasil ? 'Cache berhasil dihapus.' : 'Gagal menghapus cache.',
      danger: !berhasil,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final mode = ref.watch(themeModeProvider);
    final gps = ref.watch(gpsPriorityProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Pengaturan')),
      body: AppPage(
        children: [
          const SizedBox(height: 4),
          Text(
            'Tampilan',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: tone.textMuted),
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
                        Icon(
                          Icons.contrast_rounded,
                          size: 20,
                          color: tone.textMuted,
                        ),
                        const SizedBox(width: 14),
                        Text(
                          'Tema aplikasi',
                          style: Theme.of(context).textTheme.titleSmall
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
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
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
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              AppSwitchRow(
                icon: Icons.my_location_rounded,
                label: 'Prioritaskan lokasi GPS',
                description:
                    'Form prediksi harga langsung memakai lokasi '
                    'perangkat saat dibuka.',
                value: gps,
                onChanged: (value) =>
                    ref.read(gpsPriorityProvider.notifier).setPriority(value),
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Penyimpanan',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              AppMenuRow(
                icon: Icons.cleaning_services_outlined,
                label: 'Hapus cache',
                description:
                    'Bersihkan data sementara dan isian formulir belum dihitung',
                onTap: _confirmClearCache,
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Tentang',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 8),
          AppMenuGroup(
            children: [
              AppMenuRow(
                icon: Icons.info_outline_rounded,
                label: 'Tentang RumahPoint',
                description: 'Versi 1.0.1',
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
          'Aplikasi membantu memperkirakan harga properti dan mencari pilihan '
          'yang sesuai budget dari data properti Indonesia.\n\nVersi 1.0.1\nPBL Teknologi Informasi, Politeknik '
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

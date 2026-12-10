import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);

    return Scaffold(
      body: SafeArea(
        child: AppPage(
          maxWidth: 480,
          padding: const EdgeInsets.fromLTRB(24, 28, 24, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Image.asset(
                'assets/rumahpoint.png',
                width: 64,
                height: 64,
                errorBuilder: (_, _, _) =>
                    Icon(Icons.home_work_rounded, color: tone.accent, size: 54),
              ),
            ),
            const SizedBox(height: 32),
            Text(
              'Selamat datang di RumahPoint',
              style: theme.textTheme.displaySmall?.copyWith(
                color: tone.text,
                fontSize: 34,
                height: 1.12,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Cari rumah sesuai budget dan lihat estimasi harganya.',
              style: theme.textTheme.bodyLarge?.copyWith(
                color: tone.textSoft,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 28),
            const _FeatureTile(
              icon: Icons.payments_outlined,
              title: 'Mulai dari budget',
              description: 'Pilih lokasi dan budget untuk melihat rekomendasi.',
            ),
            const SizedBox(height: 12),
            const _FeatureTile(
              icon: Icons.calculate_outlined,
              title: 'Prediksi harga properti',
              description: 'Isi luas dan jumlah kamar untuk estimasi harga.',
            ),
            const SizedBox(height: 18),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.history_rounded, color: tone.textMuted, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Riwayat prediksi tersimpan di perangkat.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tone.textMuted,
                      height: 1.5,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 28),
            AppButton(
              label: 'Mulai Sekarang',
              icon: Icons.arrow_forward_rounded,
              onPressed: () => context.go('/login'),
            ),
            const SizedBox(height: 10),
            Text(
              'Masuk atau daftar untuk mulai.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: tone.textMuted),
            ),
          ],
        ),
      ),
    );
  }
}

class _FeatureTile extends StatelessWidget {
  const _FeatureTile({
    required this.icon,
    required this.title,
    required this.description,
  });

  final IconData icon;
  final String title;
  final String description;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);

    return AppCard(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: tone.accent, size: 24),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: theme.textTheme.titleSmall),
                const SizedBox(height: 5),
                Text(
                  description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: tone.textMuted,
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

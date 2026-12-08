import 'package:flutter/material.dart';

import '../theme.dart';

/// Ditampilkan selama sesi lokal dipulihkan, supaya aplikasi tidak sempat
/// menampilkan onboarding lalu melompat ke Beranda.
class SplashScreen extends StatelessWidget {
  const SplashScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Image.asset(
                'assets/rumahpoint.png',
                width: 88,
                height: 88,
                errorBuilder: (_, _, _) => Container(
                  width: 88,
                  height: 88,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.primary,
                    borderRadius: BorderRadius.circular(24),
                  ),
                  child: Icon(
                    Icons.home_work_rounded,
                    color: tone.onPrimary,
                    size: 44,
                  ),
                ),
              ),
              const SizedBox(height: 24),
              Text(
                'RumahPoint',
                style: theme.textTheme.headlineSmall?.copyWith(
                  color: tone.text,
                ),
              ),
              const SizedBox(height: 20),
              const SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.5),
              ),
              const SizedBox(height: 14),
              Text(
                'Menyiapkan akunmu…',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: tone.textMuted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

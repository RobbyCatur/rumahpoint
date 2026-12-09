import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../../prediction/presentation/providers/prediction_providers.dart';
import '../../../tutorial/domain/tutorial_target.dart';
import '../../../tutorial/presentation/tutorial_anchors.dart';
import '../../../tutorial/presentation/tutorial_picker.dart';
import '../../domain/entities/user.dart';
import '../providers/user_providers.dart';
import 'help_regulation_screen.dart';
import 'personal_info_screen.dart';
import 'region_preference_screen.dart';
import 'settings_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tone = AppTone.of(context);
    final userState = ref.watch(userProvider);
    final wilayah = ref.watch(wilayahPreferenceProvider);
    // Key stabil untuk panduan: `TutorialOverlay` mengukur posisi menu yang
    // sedang dijelaskan lewat key ini.
    final anchors = ref.read(tutorialAnchorsProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Profil'),
        actions: [
          IconButton(
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const SettingsScreen()),
            ),
            icon: const Icon(Icons.settings_outlined),
            tooltip: 'Pengaturan aplikasi',
          ),
        ],
      ),
      body: userState.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, stack) => AppEmptyState(
          icon: Icons.error_outline_rounded,
          title: 'Profil gagal dimuat',
          message: 'Coba buka halaman ini sekali lagi. Kalau masih gagal, '
              'keluar lalu masuk kembali.',
          action: AppButton(
            label: 'Keluar dari akun',
            variant: AppButtonVariant.outline,
            onPressed: () =>
                ref.read(authControllerProvider.notifier).keluar(),
          ),
        ),
        data: (user) {
          if (user == null) {
            return const AppEmptyState(
              icon: Icons.person_off_outlined,
              title: 'Sesi tidak ditemukan',
              message: 'Masuk kembali untuk membuka profil dan riwayat.',
            );
          }

          return AppPage(
            children: [
              const SizedBox(height: 4),
              _ProfileHeader(
                user: user,
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => const PersonalInfoScreen(),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              AppMenuGroup(
                title: 'Akun',
                children: [
                  AppMenuRow(
                    key: anchors.keyFor(TutorialTarget.profilInfoPribadi),
                    icon: Icons.person_outline_rounded,
                    label: 'Informasi pribadi',
                    description: 'Nama, foto, email, dan sandi',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const PersonalInfoScreen(),
                      ),
                    ),
                  ),
                  AppMenuRow(
                    icon: Icons.location_on_outlined,
                    label: 'Preferensi wilayah',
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
                  AppMenuRow(
                    icon: Icons.settings_outlined,
                    label: 'Pengaturan aplikasi',
                    description: 'Tema, lokasi GPS, dan mode gelap',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => const SettingsScreen()),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              AppMenuGroup(
                title: 'Bantuan',
                children: [
                  AppMenuRow(
                    key: anchors.keyFor(TutorialTarget.profilPanduan),
                    icon: Icons.menu_book_outlined,
                    label: 'Panduan aplikasi',
                    description: 'Cara memakai prediksi dan rekomendasi',
                    onTap: () => showTutorialPicker(context),
                  ),
                  AppMenuRow(
                    key: anchors.keyFor(TutorialTarget.profilBantuan),
                    icon: Icons.help_outline_rounded,
                    label: 'Bantuan dan ketentuan',
                    description: 'FAQ, privasi, dan disclaimer',
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => const HelpRegulationScreen(),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              OutlinedButton.icon(
                onPressed: () => _konfirmasiKeluar(context, ref),
                icon: Icon(Icons.logout_rounded, size: 18, color: tone.negative),
                label: Text(
                  'Keluar dari akun',
                  style: TextStyle(color: tone.negative),
                ),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  side: BorderSide(
                    color: tone.negative.withValues(alpha: 0.4),
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Center(
                child: Text(
                  'RumahPoint 1.0.0',
                  style: TextStyle(fontSize: 11.5, color: tone.textMuted),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _konfirmasiKeluar(BuildContext context, WidgetRef ref) async {
    final tone = AppTone.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Keluar dari akun?'),
        content: const Text(
          'Riwayat di perangkat tetap tersimpan. Kamu perlu masuk lagi untuk '
          'membuka prediksi dan riwayat.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            style: TextButton.styleFrom(foregroundColor: tone.negative),
            child: const Text('Keluar'),
          ),
        ],
      ),
    );
    if (ok == true) {
      await ref.read(authControllerProvider.notifier).keluar();
    }
  }
}

class _ProfileHeader extends StatelessWidget {
  const _ProfileHeader({required this.user, required this.onTap});

  final User user;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return AppCard(
      onTap: onTap,
      semanticLabel: 'Buka informasi pribadi',
      padding: const EdgeInsets.all(18),
      child: Row(
        children: [
          _Avatar(user: user),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.nama,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: tone.text,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  user.email,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: tone.textMuted),
                ),
                const SizedBox(height: 8),
                const StatusBadge(
                  label: 'Akun aktif',
                  tone: StatusBadgeTone.positive,
                ),
              ],
            ),
          ),
          Icon(Icons.chevron_right_rounded, size: 20, color: tone.textMuted),
        ],
      ),
    );
  }
}

class _Avatar extends StatelessWidget {
  const _Avatar({required this.user});

  final User user;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final image = _foto(user.avatarBase64);
    return Container(
      width: 64,
      height: 64,
      decoration: BoxDecoration(
        color: tone.tintBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: tone.tintBorder),
      ),
      clipBehavior: Clip.antiAlias,
      child: image == null
          ? Center(
              child: Text(
                _inisial(user.nama),
                style: TextStyle(
                  color: tone.tintText,
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                ),
              ),
            )
          : Image(image: image, fit: BoxFit.cover),
    );
  }

  ImageProvider<Object>? _foto(String? base64) {
    if (base64 == null) return null;
    try {
      return MemoryImage(base64Decode(base64));
    } catch (_) {
      return null;
    }
  }

  String _inisial(String nama) {
    final parts = nama.trim().split(RegExp(r'\s+'));
    if (parts.isEmpty || parts.first.isEmpty) return '?';
    if (parts.length == 1) return parts.first[0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }
}

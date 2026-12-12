import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../../auth/presentation/providers/auth_providers.dart';
import '../../domain/entities/user.dart';
import '../providers/user_providers.dart';

enum _AksiFoto { galeri, kamera, hapus }

class PersonalInfoScreen extends ConsumerStatefulWidget {
  const PersonalInfoScreen({super.key});

  @override
  ConsumerState<PersonalInfoScreen> createState() => _PersonalInfoScreenState();
}

class _PersonalInfoScreenState extends ConsumerState<PersonalInfoScreen> {
  final _sandiKey = GlobalKey<FormState>();
  final _lamaCtrl = TextEditingController();
  final _baruCtrl = TextEditingController();
  final _ulangCtrl = TextEditingController();

  bool _obscureLama = true;
  bool _obscureBaru = true;
  bool _obscureUlang = true;
  bool _pickingPhoto = false;
  bool _menyimpanSandi = false;
  String? _galatSandi;

  @override
  void dispose() {
    _lamaCtrl.dispose();
    _baruCtrl.dispose();
    _ulangCtrl.dispose();
    super.dispose();
  }

  Future<void> _gantiFoto() async {
    if (_pickingPhoto) return;
    final aksi = await showModalBottomSheet<_AksiFoto>(
      context: context,
      backgroundColor: AppTone.of(context).surface,
      shape: const RoundedRectangleBorder(
        borderRadius:
            BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('Pilih dari galeri'),
              onTap: () => Navigator.pop(context, _AksiFoto.galeri),
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined),
              title: const Text('Ambil dengan kamera'),
              onTap: () => Navigator.pop(context, _AksiFoto.kamera),
            ),
            if (ref.read(userProvider).value?.avatarBase64 != null)
              ListTile(
                leading: Icon(Icons.delete_outline_rounded,
                    color: AppTone.of(context).negative),
                title: Text(
                  'Hapus foto',
                  style: TextStyle(color: AppTone.of(context).negative),
                ),
                onTap: () => Navigator.pop(context, _AksiFoto.hapus),
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (aksi == null || !mounted) return;

    if (aksi == _AksiFoto.hapus) {
      final failure =
          await ref.read(userProvider.notifier).updateProfilePhoto(null);
      if (!mounted) return;
      showAppSnackBar(
        context,
        failure?.message ?? 'Foto profil dihapus.',
        danger: failure != null,
      );
      return;
    }

    setState(() => _pickingPhoto = true);
    try {
      final owner = ref.read(userProvider.notifier);
      final picked = await ImagePicker().pickImage(
        source: aksi == _AksiFoto.kamera
            ? ImageSource.camera
            : ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 800,
      );
      if (picked == null || !mounted) return;
      final encoded = base64Encode(await picked.readAsBytes());
      final failure =
          await owner.updateProfilePhoto(encoded);
      if (!mounted) return;
      if (failure != null) {
        showAppSnackBar(context, failure.message, danger: true);
      } else {
        showAppSnackBar(context, 'Foto profil diperbarui.');
      }
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Foto gagal dipakai. Coba pilih gambar lain.',
          danger: true,
        );
      }
    } finally {
      if (mounted) setState(() => _pickingPhoto = false);
    }
  }

  Future<void> _simpanSandi() async {
    if (_menyimpanSandi) return;
    if (!(_sandiKey.currentState?.validate() ?? false)) return;
    setState(() {
      _menyimpanSandi = true;
      _galatSandi = null;
    });
    final authNotifier = ref.read(authControllerProvider.notifier);
    final failure = await authNotifier.gantiSandi(
          oldPassword: _lamaCtrl.text,
          newPassword: _baruCtrl.text,
        );
    if (failure != null) {
      if (!mounted) return;
      setState(() {
        _menyimpanSandi = false;
        _galatSandi = failure.message;
      });
      return;
    }
    if (!mounted) {
      authNotifier.selesaikanGantiSandi();
      return;
    }
    setState(() => _menyimpanSandi = false);
    await showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (dialogContext) => PopScope(
        canPop: false,
        child: AlertDialog(
          title: const Text('Sandi berhasil diganti'),
          content: const Text(
            'Semua sesi di perangkat lain sudah keluar. Masuk lagi memakai '
            'sandi baru.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Mengerti'),
            ),
          ],
        ),
      ),
    );
    authNotifier.selesaikanGantiSandi();
  }

  @override
  Widget build(BuildContext context) {
    final userState = ref.watch(userProvider);
    final user = userState.value;

    return Scaffold(
      appBar: AppBar(title: const Text('Informasi pribadi')),
      body: user == null
          ? const AppEmptyState(
              icon: Icons.person_off_outlined,
              title: 'Data akun belum tersedia',
              message: 'Masuk kembali untuk melihat informasi akun.',
            )
          : AppPage(
              children: [
                const SizedBox(height: 8),
                Center(
                  child: Column(
                    children: [
                      _AvatarBesar(
                        user: user,
                        picking: _pickingPhoto,
                        onTap: _gantiFoto,
                      ),
                      const SizedBox(height: 8),
                      TextButton(
                        onPressed: _pickingPhoto ? null : _gantiFoto,
                        child: Text(
                          _pickingPhoto ? 'Menyiapkan foto...' : 'Ganti foto',
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                AppCard(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Column(
                    children: [
                      _InfoRow(
                        icon: Icons.person_outline_rounded,
                        label: 'Nama',
                        value: user.nama,
                      ),
                      Divider(
                        height: 1,
                        color: AppTone.of(context).border,
                      ),
                      _InfoRow(
                        icon: Icons.email_outlined,
                        label: 'Email',
                        value: user.email,
                        trailing: const StatusBadge(
                          label: 'Tetap',
                          tone: StatusBadgeTone.neutral,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  'Nama dan email mengikuti data akun dan tidak bisa diubah '
                  'dari aplikasi. Hubungi admin lewat kanal bantuan bila perlu '
                  'memperbaikinya.',
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.5,
                    color: AppTone.of(context).textMuted,
                  ),
                ),
                const SizedBox(height: 28),
                Text(
                  'Ganti sandi',
                  style: Theme.of(context)
                      .textTheme
                      .titleMedium
                      ?.copyWith(color: AppTone.of(context).text),
                ),
                const SizedBox(height: 4),
                Text(
                  'Masukkan sandi lama sebagai verifikasi. Setelah berhasil, '
                  'semua sesi perangkat dicabut.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: AppTone.of(context).textMuted),
                ),
                const SizedBox(height: 10),
                const AppNote(
                  message:
                      'Fitur ini berlaku untuk akun email dan sandi. Akun '
                      'Google Sign-In memakai autentikasi Google dan dapat '
                      'menggunakan menu Lupa kata sandi di layar masuk bila '
                      'ingin menambahkan sandi.',
                  tone: AppNoteTone.info,
                ),
                const SizedBox(height: 14),
                Form(
                  key: _sandiKey,
                  child: Column(
                    children: [
                      _SandiField(
                        controller: _lamaCtrl,
                        label: 'Sandi lama',
                        obscure: _obscureLama,
                        onToggle: () =>
                            setState(() => _obscureLama = !_obscureLama),
                        validator: (v) => v == null || v.isEmpty
                            ? 'Sandi lama wajib diisi'
                            : null,
                      ),
                      const SizedBox(height: 12),
                      _SandiField(
                        controller: _baruCtrl,
                        label: 'Sandi baru',
                        obscure: _obscureBaru,
                        onToggle: () =>
                            setState(() => _obscureBaru = !_obscureBaru),
                        validator: (v) {
                          if (v == null || v.isEmpty) {
                            return 'Sandi baru wajib diisi';
                          }
                          if (v.length < 8) {
                            return 'Sandi baru minimal 8 karakter';
                          }
                          if (v == _lamaCtrl.text) {
                            return 'Sandi baru harus berbeda dari sandi lama';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 12),
                      _SandiField(
                        controller: _ulangCtrl,
                        label: 'Ulangi sandi baru',
                        obscure: _obscureUlang,
                        onToggle: () =>
                            setState(() => _obscureUlang = !_obscureUlang),
                        validator: (v) => v != _baruCtrl.text
                            ? 'Ulangan sandi belum sama'
                            : null,
                      ),
                      if (_galatSandi != null) ...[
                        const SizedBox(height: 12),
                        AppNote(
                          message: _galatSandi!,
                          tone: AppNoteTone.danger,
                        ),
                      ],
                      const SizedBox(height: 16),
                      AppButton(
                        label: 'Simpan sandi baru',
                        loading: _menyimpanSandi,
                        onPressed: _menyimpanSandi ? null : _simpanSandi,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 28),
                Center(
                  child: Text(
                    'RumahPoint 1.0.0',
                    style: TextStyle(
                      fontSize: 11.5,
                      color: AppTone.of(context).textMuted,
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}

class _AvatarBesar extends StatelessWidget {
  const _AvatarBesar({
    required this.user,
    required this.picking,
    required this.onTap,
  });

  final User user;
  final bool picking;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final image = _foto(user.avatarBase64);
    return GestureDetector(
      onTap: picking ? null : onTap,
      child: Stack(
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: BoxDecoration(
              color: tone.tintBg,
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: tone.tintBorder),
            ),
            clipBehavior: Clip.antiAlias,
            child: image == null
                ? Center(
                    child: Text(
                      _inisial(user.nama),
                      style: TextStyle(
                        color: tone.tintText,
                        fontSize: 30,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  )
                : Image(image: image, fit: BoxFit.cover),
          ),
          Positioned(
            right: 0,
            bottom: 0,
            child: Container(
              width: 32,
              height: 32,
              decoration: BoxDecoration(
                color: tone.primary,
                shape: BoxShape.circle,
                border: Border.all(color: tone.surface, width: 2),
              ),
              child: Icon(
                picking ? Icons.hourglass_top_rounded : Icons.camera_alt_outlined,
                size: 16,
                color: tone.onPrimary,
              ),
            ),
          ),
        ],
      ),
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

class _InfoRow extends StatelessWidget {
  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.trailing,
  });

  final IconData icon;
  final String label;
  final String value;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Icon(icon, size: 20, color: tone.textMuted),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: tone.textMuted),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: tone.text,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ],
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}

class _SandiField extends StatelessWidget {
  const _SandiField({
    required this.controller,
    required this.label,
    required this.obscure,
    required this.onToggle,
    required this.validator,
  });

  final TextEditingController controller;
  final String label;
  final bool obscure;
  final VoidCallback onToggle;
  final String? Function(String?) validator;

  @override
  Widget build(BuildContext context) {
    return TextFormField(
      controller: controller,
      obscureText: obscure,
      validator: validator,
      autofillHints: const [AutofillHints.password],
      decoration: InputDecoration(
        labelText: label,
        prefixIcon: const Icon(Icons.lock_outline_rounded, size: 20),
        suffixIcon: IconButton(
          onPressed: onToggle,
          tooltip: obscure ? 'Tampilkan sandi' : 'Sembunyikan sandi',
          icon: Icon(
            obscure
                ? Icons.visibility_outlined
                : Icons.visibility_off_outlined,
            size: 20,
          ),
        ),
      ),
    );
  }
}

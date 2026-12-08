import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/presentation/providers/auth_providers.dart';
import '../core/ui/app_widgets.dart';
import '../theme.dart';

/// Konfirmasi kode 6 digit yang dikirim ke email saat pendaftaran.
/// Setelah berhasil, AuthController membuka sesi dan router mengarahkan ke
/// beranda tanpa perlu login ulang.
class EmailVerificationScreen extends ConsumerStatefulWidget {
  const EmailVerificationScreen({super.key, required this.email});

  final String email;

  @override
  ConsumerState<EmailVerificationScreen> createState() =>
      _EmailVerificationScreenState();
}

class _EmailVerificationScreenState
    extends ConsumerState<EmailVerificationScreen> {
  final _kode = TextEditingController();
  final _formKey = GlobalKey<FormState>();
  bool _mengirim = false;
  bool _mengirimUlang = false;
  String? _error;
  int _detikKirimUlang = 0;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _mulaiJeda();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _kode.dispose();
    super.dispose();
  }

  void _mulaiJeda() {
    _timer?.cancel();
    setState(() => _detikKirimUlang = 60);
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted) return;
      if (_detikKirimUlang <= 1) {
        timer.cancel();
        setState(() => _detikKirimUlang = 0);
      } else {
        setState(() => _detikKirimUlang--);
      }
    });
  }

  Future<void> _verifikasi() async {
    if (_mengirim || _mengirimUlang) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _mengirim = true;
      _error = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .verifikasiEmail(email: widget.email, code: _kode.text.trim());
    if (!mounted) return;
    setState(() => _mengirim = false);
    if (failure != null) {
      setState(() => _error = failure.message);
    }
    // Sukses: router melihat AuthStatus.masuk lalu membuka /beranda.
  }

  Future<void> _kirimUlang() async {
    if (_detikKirimUlang > 0 || _mengirim || _mengirimUlang) return;
    setState(() {
      _error = null;
      _mengirimUlang = true;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .kirimUlangKode(email: widget.email);
    if (!mounted) return;
    setState(() => _mengirimUlang = false);
    if (failure != null) {
      setState(() => _error = failure.message);
      return;
    }
    _mulaiJeda();
    showAppSnackBar(context, 'Kode baru sudah dikirim.');
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Verifikasi Email')),
      body: SafeArea(
        top: false,
        child: AppPage(
          maxWidth: 480,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: tone.tintBg,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                  border: Border.all(color: tone.tintBorder),
                ),
                child: Icon(
                  Icons.mark_email_read_outlined,
                  color: tone.accent,
                  size: 30,
                ),
              ),
            ),
            const SizedBox(height: 22),
            const PageIntro(title: 'Cek email kamu'),
            const SizedBox(height: 10),
            Text(
              widget.email.isEmpty
                  ? 'Masukkan kode 6 digit yang dikirim ke email kamu.'
                  : 'Kami mengirim kode 6 digit ke ${widget.email}. '
                        'Kode berlaku 10 menit.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: tone.textSoft,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 24),
            AppCard(
              child: Form(
                key: _formKey,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: _kode,
                      enabled: !_mengirim && !_mengirimUlang,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      onFieldSubmitted: (_) => _verifikasi(),
                      textAlign: TextAlign.center,
                      maxLength: 6,
                      autofillHints: const [AutofillHints.oneTimeCode],
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: tone.text,
                        letterSpacing: 8,
                        fontWeight: FontWeight.bold,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Kode verifikasi',
                        counterText: '',
                        prefixIcon: Icon(Icons.pin_outlined),
                      ),
                      validator: (v) => (v == null || v.trim().length != 6)
                          ? 'Masukkan 6 digit kode'
                          : null,
                    ),
                    if (_error != null) ...[
                      const SizedBox(height: 14),
                      AppNote(tone: AppNoteTone.danger, message: _error!),
                    ],
                    const SizedBox(height: 20),
                    AppButton(
                      label: _mengirim ? 'Memverifikasi...' : 'Verifikasi',
                      loading: _mengirim,
                      icon: Icons.verified_outlined,
                      onPressed: _mengirimUlang || widget.email.isEmpty
                          ? null
                          : _verifikasi,
                    ),
                    const SizedBox(height: 6),
                    TextButton(
                      onPressed:
                          _detikKirimUlang > 0 ||
                              _mengirim ||
                              _mengirimUlang ||
                              widget.email.isEmpty
                          ? null
                          : _kirimUlang,
                      child: Text(
                        _mengirimUlang
                            ? 'Mengirim kode...'
                            : _detikKirimUlang > 0
                            ? 'Kirim ulang dalam $_detikKirimUlang detik'
                            : 'Kirim ulang kode',
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Belum menemukan emailnya? Periksa folder spam sebelum '
              'meminta kode baru.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: tone.textMuted,
                height: 1.5,
              ),
            ),
            TextButton(
              onPressed: _mengirim || _mengirimUlang
                  ? null
                  : () => Navigator.of(context).pop(),
              child: const Text('Ganti email'),
            ),
            if (widget.email.isEmpty)
              const AppNote(
                tone: AppNoteTone.danger,
                message:
                    'Email tidak terbaca. Kembali ke login lalu coba '
                    'lagi atau hubungi admin.',
              ),
          ],
        ),
      ),
    );
  }
}

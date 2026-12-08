import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';
import '../features/auth/presentation/providers/auth_providers.dart';
import '../features/user/presentation/screens/contact_us_screen.dart';

/// Reset kata sandi dua langkah: minta kode ke email, lalu masukkan kode dan
/// sandi baru. Admin tetap menjadi jalur cadangan bila email tidak bisa diakses.
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _kode = TextEditingController();
  final _sandi = TextEditingController();
  final _konfirmasi = TextEditingController();
  bool _kodeTerkirim = false;
  bool _selesai = false;
  bool _memproses = false;
  String? _error;
  int _detikKirimUlang = 0;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    _email.dispose();
    _kode.dispose();
    _sandi.dispose();
    _konfirmasi.dispose();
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

  Future<void> _mintaKode({bool kirimUlang = false}) async {
    if (_memproses) return;
    if (!kirimUlang && !(_formKey.currentState?.validate() ?? false)) return;
    final email = _email.text.trim();
    if (email.isEmpty || !email.contains('@')) {
      setState(() => _error = 'Masukkan email yang valid');
      return;
    }
    setState(() {
      _memproses = true;
      _error = null;
    });
    final auth = ref.read(authControllerProvider.notifier);
    final failure = kirimUlang
        ? await auth.kirimUlangKode(email: email, purpose: 'lupa_sandi')
        : await auth.mintaResetSandi(email: email);
    if (!mounted) return;
    setState(() => _memproses = false);
    if (failure != null) {
      setState(() => _error = failure.message);
      return;
    }
    setState(() => _kodeTerkirim = true);
    _mulaiJeda();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          kirimUlang
              ? 'Kode baru sudah dikirim.'
              : 'Jika email terdaftar, kode reset sudah dikirim.',
        ),
      ),
    );
  }

  Future<void> _reset() async {
    if (_memproses) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _memproses = true;
      _error = null;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .resetSandi(
          email: _email.text.trim(),
          code: _kode.text.trim(),
          newPassword: _sandi.text,
        );
    if (!mounted) return;
    setState(() => _memproses = false);
    if (failure != null) {
      setState(() => _error = failure.message);
      return;
    }
    _timer?.cancel();
    setState(() => _selesai = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Lupa Password')),
      body: SafeArea(
        top: false,
        child: AppPage(
          maxWidth: 480,
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 32),
          children: [
            if (_selesai)
              AppEmptyState(
                icon: Icons.check_circle_outline,
                title: 'Sandi berhasil diganti',
                message:
                    'Semua sesi perangkat sudah dicabut. Masuk kembali '
                    'dengan kata sandi baru.',
                action: AppButton(
                  label: 'Kembali ke Login',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              )
            else ...[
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
                    _kodeTerkirim
                        ? Icons.mark_email_read_outlined
                        : Icons.lock_reset_rounded,
                    size: 30,
                    color: tone.accent,
                  ),
                ),
              ),
              const SizedBox(height: 22),
              PageIntro(
                title: _kodeTerkirim
                    ? 'Masukkan kode dan sandi baru'
                    : 'Atur ulang kata sandi',
                subtitle: _kodeTerkirim
                    ? 'Kode 6 digit dikirim ke ${_email.text.trim()}. '
                          'Kode berlaku 10 menit dan hanya sekali pakai.'
                    : 'Masukkan email akunmu. Kami akan mengirim kode '
                          'untuk mengatur ulang kata sandi.',
              ),
              const SizedBox(height: 24),
              AppCard(
                child: AutofillGroup(
                  child: Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _email,
                          enabled: !_memproses,
                          readOnly: _kodeTerkirim,
                          keyboardType: TextInputType.emailAddress,
                          autofillHints: const [AutofillHints.email],
                          textInputAction: _kodeTerkirim
                              ? TextInputAction.next
                              : TextInputAction.done,
                          onFieldSubmitted: _kodeTerkirim
                              ? null
                              : (_) => _mintaKode(),
                          decoration: const InputDecoration(
                            labelText: 'Alamat email',
                            prefixIcon: Icon(Icons.email_outlined),
                          ),
                          validator: (v) =>
                              v == null ||
                                  !v.contains('@') ||
                                  v.trim().length < 5
                              ? 'Masukkan email yang valid'
                              : null,
                        ),
                        if (_kodeTerkirim) ...[
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _kode,
                            enabled: !_memproses,
                            keyboardType: TextInputType.number,
                            textInputAction: TextInputAction.next,
                            textAlign: TextAlign.center,
                            maxLength: 6,
                            autofillHints: const [AutofillHints.oneTimeCode],
                            inputFormatters: [
                              FilteringTextInputFormatter.digitsOnly,
                            ],
                            style: theme.textTheme.titleLarge?.copyWith(
                              color: tone.text,
                              letterSpacing: 6,
                              fontWeight: FontWeight.bold,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Kode reset',
                              counterText: '',
                              prefixIcon: Icon(Icons.pin_outlined),
                            ),
                            validator: (v) => v == null || v.trim().length != 6
                                ? 'Masukkan 6 digit kode'
                                : null,
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _sandi,
                            enabled: !_memproses,
                            obscureText: true,
                            autofillHints: const [AutofillHints.newPassword],
                            textInputAction: TextInputAction.next,
                            decoration: const InputDecoration(
                              labelText: 'Kata sandi baru',
                              helperText: 'Gunakan minimal 8 karakter.',
                              prefixIcon: Icon(Icons.lock_outline),
                            ),
                            validator: (v) => v == null || v.length < 8
                                ? 'Kata sandi minimal 8 karakter'
                                : null,
                          ),
                          const SizedBox(height: 18),
                          TextFormField(
                            controller: _konfirmasi,
                            enabled: !_memproses,
                            obscureText: true,
                            autofillHints: const [AutofillHints.newPassword],
                            textInputAction: TextInputAction.done,
                            onFieldSubmitted: (_) => _reset(),
                            decoration: const InputDecoration(
                              labelText: 'Konfirmasi kata sandi baru',
                              prefixIcon: Icon(Icons.lock_outline),
                            ),
                            validator: (v) => v != _sandi.text
                                ? 'Kata sandi tidak cocok'
                                : null,
                          ),
                        ],
                        if (_error != null) ...[
                          const SizedBox(height: 14),
                          AppNote(tone: AppNoteTone.danger, message: _error!),
                        ],
                        const SizedBox(height: 22),
                        AppButton(
                          label: _memproses
                              ? 'Memproses...'
                              : _kodeTerkirim
                              ? 'Simpan Sandi Baru'
                              : 'Kirim Kode',
                          loading: _memproses,
                          icon: _kodeTerkirim
                              ? Icons.check_circle_outline
                              : Icons.send_outlined,
                          onPressed: _kodeTerkirim ? _reset : _mintaKode,
                        ),
                        if (_kodeTerkirim) ...[
                          const SizedBox(height: 6),
                          TextButton(
                            onPressed: _detikKirimUlang > 0 || _memproses
                                ? null
                                : () => _mintaKode(kirimUlang: true),
                            child: Text(
                              _detikKirimUlang > 0
                                  ? 'Kirim ulang dalam $_detikKirimUlang detik'
                                  : 'Kirim ulang kode',
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 18),
              TextButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(builder: (_) => const ContactUsScreen()),
                ),
                icon: const Icon(Icons.support_agent_rounded),
                label: const Text('Tidak bisa akses email? Hubungi admin'),
              ),
              TextButton(
                onPressed: _memproses
                    ? null
                    : () => Navigator.of(context).pop(),
                child: const Text('Kembali ke login'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../core/failures.dart';
import '../core/ui/app_widgets.dart';
import '../theme.dart';
import '../features/auth/presentation/providers/auth_providers.dart';
import 'privacy_screen.dart';
import 'terms_screen.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirmPassword = TextEditingController();
  bool _obscurePassword = true;
  bool _isLogin = true;
  bool _isSubmitting = false;
  String? _errorMessage;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _confirmPassword.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_isSubmitting) return;

    final isValid = _formKey.currentState?.validate() ?? false;
    if (!isValid) return;

    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });

    final auth = ref.read(authControllerProvider.notifier);
    if (_isLogin) {
      final failure = await auth.masuk(
        email: _email.text.trim(),
        password: _password.text,
      );
      if (!mounted) return;
      if (failure != null) {
        setState(() {
          _errorMessage = failure.message;
          _isSubmitting = false;
        });
        if (failure is NetworkFailure &&
            failure.code == 'email_belum_diverifikasi') {
          context.push(
            Uri(
              path: '/verifikasi-email',
              queryParameters: {'email': _email.text.trim()},
            ).toString(),
          );
        }
        return;
      }
      setState(() => _isSubmitting = false);
      return;
    }

    final hasil = await auth.daftar(
      username: _name.text.trim(),
      email: _email.text.trim(),
      password: _password.text,
    );
    if (!mounted) return;
    if (hasil.failure != null) {
      setState(() {
        _errorMessage = hasil.failure!.message;
        _isSubmitting = false;
      });
      return;
    }
    setState(() => _isSubmitting = false);
    if (hasil.emailVerifikasi != null) {
      context.push(
        Uri(
          path: '/verifikasi-email',
          queryParameters: {'email': hasil.emailVerifikasi},
        ).toString(),
      );
    }
    // Bila server langsung membuka sesi, router memindahkan ke /beranda.
  }

  Future<void> _google() async {
    if (_isSubmitting) return;
    setState(() {
      _errorMessage = null;
      _isSubmitting = true;
    });
    final failure = await ref
        .read(authControllerProvider.notifier)
        .masukGoogle();
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (failure != null) {
      setState(() => _errorMessage = failure.message);
    }
    // Sukses: router membaca AuthStatus.masuk dan memindahkan ke /beranda.
    // Batal: failure null, tidak ada pesan.
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tone = AppTone.of(context);
    return Scaffold(
      body: SafeArea(
        child: AppPage(
          maxWidth: 480,
          padding: const EdgeInsets.fromLTRB(20, 24, 20, 32),
          children: [
            Row(
              children: [
                Image.asset(
                  'assets/rumahpoint.png',
                  width: 44,
                  height: 44,
                  errorBuilder: (_, _, _) => Icon(
                    Icons.home_work_rounded,
                    color: tone.accent,
                    size: 36,
                  ),
                ),
                const SizedBox(width: 10),
                Text('RumahPoint', style: theme.textTheme.titleLarge),
              ],
            ),
            const SizedBox(height: 28),
            PageIntro(
              title: _isLogin ? 'Selamat Datang' : 'Buat Akun Baru',
              subtitle: _isLogin
                  ? 'Masuk untuk mencari rumah dari budget atau menghitung '
                        'perkiraan harga properti.'
                  : 'Buat akun, lalu verifikasi email untuk mulai '
                        'menggunakan RumahPoint.',
            ),
            const SizedBox(height: 24),
            AppCard(
              child: AutofillGroup(
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: true, label: Text('Masuk')),
                          ButtonSegment(
                            value: false,
                            label: Text('Daftar Akun'),
                          ),
                        ],
                        selected: {_isLogin},
                        onSelectionChanged: _isSubmitting
                            ? null
                            : (selection) {
                                _formKey.currentState?.reset();
                                setState(() {
                                  _isLogin = selection.first;
                                  _errorMessage = null;
                                });
                              },
                      ),
                      if (_errorMessage != null) ...[
                        const SizedBox(height: 16),
                        AppNote(
                          tone: AppNoteTone.danger,
                          message: _errorMessage!,
                        ),
                      ],
                      const SizedBox(height: 22),
                      if (!_isLogin) ...[
                        TextFormField(
                          controller: _name,
                          enabled: !_isSubmitting,
                          autofillHints: const [AutofillHints.username],
                          textInputAction: TextInputAction.next,
                          decoration: const InputDecoration(
                            labelText: 'Username',
                            helperText: '3–30 huruf, angka, titik, _ atau -',
                            prefixIcon: Icon(Icons.person_outline),
                          ),
                          validator: (value) {
                            final username = value?.trim() ?? '';
                            if (!RegExp(
                              r'^[A-Za-z0-9._-]{3,30}$',
                            ).hasMatch(username)) {
                              return 'Gunakan 3–30 huruf, angka, titik, _ atau -';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 18),
                      ],
                      TextFormField(
                        controller: _email,
                        enabled: !_isSubmitting,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: const InputDecoration(
                          labelText: 'Alamat email',
                          prefixIcon: Icon(Icons.email_outlined),
                        ),
                        validator: (value) =>
                            value == null || !value.contains('@')
                            ? 'Masukkan email yang valid'
                            : null,
                      ),
                      const SizedBox(height: 18),
                      TextFormField(
                        controller: _password,
                        enabled: !_isSubmitting,
                        obscureText: _obscurePassword,
                        autofillHints: [
                          _isLogin
                              ? AutofillHints.password
                              : AutofillHints.newPassword,
                        ],
                        textInputAction: _isLogin
                            ? TextInputAction.done
                            : TextInputAction.next,
                        onFieldSubmitted: _isLogin ? (_) => _submit() : null,
                        decoration: InputDecoration(
                          labelText: 'Kata sandi',
                          prefixIcon: const Icon(Icons.lock_outline),
                          suffixIcon: IconButton(
                            tooltip: _obscurePassword
                                ? 'Tampilkan kata sandi'
                                : 'Sembunyikan kata sandi',
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_outlined
                                  : Icons.visibility_off_outlined,
                            ),
                          ),
                        ),
                        validator: (value) => value == null || value.length < 8
                            ? 'Kata sandi minimal 8 karakter'
                            : null,
                      ),
                      if (!_isLogin) ...[
                        const SizedBox(height: 18),
                        TextFormField(
                          controller: _confirmPassword,
                          enabled: !_isSubmitting,
                          obscureText: _obscurePassword,
                          autofillHints: const [AutofillHints.newPassword],
                          textInputAction: TextInputAction.done,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: const InputDecoration(
                            labelText: 'Konfirmasi kata sandi',
                            prefixIcon: Icon(Icons.lock_outline),
                          ),
                          validator: (value) => value != _password.text
                              ? 'Kata sandi tidak cocok'
                              : null,
                        ),
                      ],
                      if (_isLogin)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton(
                            onPressed: _isSubmitting
                                ? null
                                : () => context.push('/forgot-password'),
                            child: const Text('Lupa password?'),
                          ),
                        )
                      else
                        const SizedBox(height: 22),
                      AppButton(
                        label: _isSubmitting
                            ? 'Memproses...'
                            : _isLogin
                            ? 'Masuk Sekarang'
                            : 'Daftar Sekarang',
                        loading: _isSubmitting,
                        icon: Icons.arrow_forward_rounded,
                        onPressed: _submit,
                      ),
                      // google_sign_in 7 memakai tombol SDK tersendiri di web.
                      if (_isLogin && !kIsWeb) ...[
                        const SizedBox(height: 12),
                        OutlinedButton.icon(
                          onPressed: _isSubmitting ? null : _google,
                          icon: const Text(
                            'G',
                            style: TextStyle(
                              color: Color(0xFF4285F4),
                              fontSize: 20,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          label: const Text('Masuk dengan Google'),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(height: 20),
            Text(
              'Dengan melanjutkan, kamu menyetujui ketentuan layanan '
              'dan kebijakan privasi RumahPoint.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(color: tone.textMuted),
            ),
            Wrap(
              alignment: WrapAlignment.center,
              children: [
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const TermsScreen()),
                  ),
                  child: const Text('Ketentuan layanan'),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => const PrivacyScreen()),
                  ),
                  child: const Text('Kebijakan privasi'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

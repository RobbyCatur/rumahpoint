import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../features/auth/presentation/providers/auth_providers.dart';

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
    final failure = _isLogin
        ? await auth.masuk(
            email: _email.text.trim(),
            password: _password.text,
          )
        : await auth.daftar(
            username: _name.text.trim(),
            email: _email.text.trim(),
            password: _password.text,
          );

    if (!mounted) return;
    if (failure != null) {
      setState(() {
        _errorMessage = failure.message;
        _isSubmitting = false;
      });
      return;
    }

    // Sukses: router membaca AuthStatus.masuk dan memindahkan ke /beranda.
    setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Image.asset(
                        'assets/rumahpoint.png',
                        width: 64,
                        height: 64,
                        errorBuilder: (_, _, _) => Container(
                          width: 64,
                          height: 64,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: theme.colorScheme.primary,
                            borderRadius: BorderRadius.circular(18),
                          ),
                          child: const Icon(
                            Icons.home_work_rounded,
                            color: Colors.white,
                            size: 32,
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Text(
                          _isLogin ? 'Selamat Datang' : 'Buat Akun Baru',
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: isDark
                          ? const Color(0xFF1E293B)
                          : const Color(0xFFFFFBEB),
                      borderRadius: BorderRadius.circular(18),
                      border: Border.all(
                        color: isDark
                            ? const Color(0xFF334155)
                            : const Color(0xFFFDE68A),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Value Props',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Estimasi harga rumah di seluruh kota di Indonesia hanya dalam hitungan detik.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                        const SizedBox(height: 12),
                        const Wrap(
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            _ValueProp(
                              icon: Icons.bolt_rounded,
                              label: 'Cepat',
                            ),
                            _ValueProp(
                              icon: Icons.analytics_outlined,
                              label: 'Berbasis data',
                            ),
                            _ValueProp(
                              icon: Icons.history_rounded,
                              label: 'Riwayat tersimpan',
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 16),
                      child: Form(
                        key: _formKey,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SegmentedButton<bool>(
                              segments: const [
                                ButtonSegment(
                                  value: true,
                                  label: Text('Masuk'),
                                ),
                                ButtonSegment(
                                  value: false,
                                  label: Text('Daftar Akun'),
                                ),
                              ],
                              selected: {_isLogin},
                              onSelectionChanged: (selection) {
                                _formKey.currentState?.reset();
                                setState(() {
                                  _isLogin = selection.first;
                                  _isSubmitting = false;
                                  _errorMessage = null;
                                });
                              },
                            ),
                            if (_errorMessage != null) ...[
                              const SizedBox(height: 14),
                              Text(
                                _errorMessage!,
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: theme.colorScheme.error,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                            const SizedBox(height: 18),
                            if (!_isLogin) ...[
                              TextFormField(
                                controller: _name,
                                textCapitalization: TextCapitalization.none,
                                decoration: const InputDecoration(
                                  labelText: 'Username',
                                  helperText:
                                      '3–30 karakter: huruf, angka, titik, '
                                      'garis bawah, atau dasbor',
                                  prefixIcon: Icon(Icons.person_outline),
                                ),
                                validator: (value) {
                                  final username = value?.trim() ?? '';
                                  if (!RegExp(r'^[A-Za-z0-9._-]{3,30}$')
                                      .hasMatch(username)) {
                                    return 'Gunakan 3–30 huruf, angka, titik, '
                                        'garis bawah, atau dasbor';
                                  }
                                  return null;
                                },
                              ),
                              const SizedBox(height: 14),
                            ],
                            TextFormField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              decoration: const InputDecoration(
                                labelText: 'Alamat email',
                                prefixIcon: Icon(Icons.email_outlined),
                              ),
                              validator: (value) =>
                                  value == null || !value.contains('@')
                                  ? 'Masukkan email yang valid'
                                  : null,
                            ),
                            const SizedBox(height: 14),
                            TextFormField(
                              controller: _password,
                              obscureText: _obscurePassword,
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
                              validator: (value) =>
                                  value == null || value.length < 8
                                  ? 'Kata sandi minimal 8 karakter'
                                  : null,
                            ),
                            if (!_isLogin) ...[
                              const SizedBox(height: 14),
                              TextFormField(
                                controller: _confirmPassword,
                                obscureText: _obscurePassword,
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
                                  onPressed: () =>
                                      context.push('/forgot-password'),
                                  child: const Text('Lupa password?'),
                                ),
                              ),
                            const SizedBox(height: 4),
                            FilledButton.icon(
                              onPressed: _isSubmitting ? null : _submit,
                              icon: Icon(
                                _isSubmitting
                                    ? Icons.hourglass_top_rounded
                                    : Icons.arrow_forward_rounded,
                              ),
                              label: Text(
                                _isSubmitting
                                    ? 'Memproses...'
                                    : _isLogin
                                    ? 'Masuk Sekarang'
                                    : 'Daftar Sekarang',
                              ),
                            ),
                            if (_isLogin) ...[
                              const SizedBox(height: 10),
                              OutlinedButton.icon(
                                onPressed: () {},
                                icon: const Text(
                                  'G',
                                  style: TextStyle(
                                    color: Color(0xFF4285F4),
                                    fontSize: 20,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                label: const Text('Sign in dengan Google'),
                              ),
                            ],
                            const SizedBox(height: 14),
                            Text(
                              _isLogin
                                  ? 'Dengan masuk, Anda menyetujui Ketentuan Layanan & Kebijakan Privasi.'
                                  : 'Dengan daftar, Anda menyetujui Ketentuan Layanan & Kebijakan Privasi.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : Colors.grey.shade600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ValueProp extends StatelessWidget {
  const _ValueProp({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(
          icon,
          size: 16,
          color: Theme.of(context).brightness == Brightness.dark
              ? const Color(0xFFF59E0B)
              : const Color(0xFFB45309),
        ),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.labelMedium),
      ],
    );
  }
}

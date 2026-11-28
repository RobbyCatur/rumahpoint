import 'package:flutter/material.dart';

import '../features/user/presentation/screens/contact_us_screen.dart';

/// Reset kata sandi di Rumah Point diproses admin (tanpa layanan email).
/// Layar ini sengaja tidak menjanjikan tautan yang dikirim, karena tidak ada
/// backend pengirim email; sandi sementara diberikan admin lewat kanal resmi.
class ForgotPasswordScreen extends StatelessWidget {
  const ForgotPasswordScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Lupa Password')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Icon(Icons.lock_reset_rounded, size: 72),
              const SizedBox(height: 20),
              Text(
                'Atur ulang password',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
              ),
              const SizedBox(height: 16),
              const Text(
                'Penggantian kata sandi diproses oleh admin. Hubungi tim Rumah Point '
                'lewat kanal resmi, lalu sampaikan email akun Anda. Admin akan '
                'memberikan kata sandi sementara yang berlaku sekali masuk.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              FilledButton.icon(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const ContactUsScreen(),
                  ),
                ),
                icon: const Icon(Icons.support_agent_rounded),
                label: const Text('Hubungi Admin'),
              ),
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Kembali ke login'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

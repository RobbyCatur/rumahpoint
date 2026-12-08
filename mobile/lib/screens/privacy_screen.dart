import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';
import '../features/user/presentation/screens/contact_us_screen.dart';

class PrivacyScreen extends StatelessWidget {
  const PrivacyScreen({super.key});

  static const _sections = [
    (
      title: 'Data yang Kami Kumpulkan',
      items: [
        'Nama dan alamat email saat registrasi akun.',
        'Riwayat prediksi mencakup parameter properti yang Anda masukkan (luas, kamar, lokasi) dan hasil estimasi.',
        'Informasi sesi akun, termasuk perangkat dan alamat IP yang dicatat server saat autentikasi.',
      ],
    ),
    (
      title: 'Cara Kami Menyimpan Data',
      items: [
        'Riwayat prediksi disimpan secara lokal di perangkat Anda.',
        'Kredensial login (token JWT) disimpan di secure storage yang terenkripsi.',
        'Kami tidak menyimpan kata sandi Anda dalam bentuk teks biasa.',
      ],
    ),
    (
      title: 'Penggunaan & Pembagian Data',
      items: [
        'Parameter properti dikirim ke server prediksi untuk menghitung estimasi. Model dilatih dari dataset properti yang dikelola tim.',
        'Data tidak dibagikan kepada pihak komersial ketiga.',
        'Informasi agregat (tanpa identitas) dapat digunakan untuk keperluan riset akademik Polinema.',
      ],
    ),
    (
      title: 'Keamanan Data',
      items: [
        'Komunikasi antara aplikasi dan server menggunakan HTTPS (TLS).',
        'Sesi akun disimpan di perangkat dan dipulihkan melalui server saat aplikasi dibuka. Masuk kembali bila sesi berakhir.',
        'Anda dapat menghapus riwayat lokal melalui tombol Hapus semua riwayat pada halaman Riwayat.',
      ],
    ),
    (
      title: 'Hak Pengguna',
      items: [
        'Anda berhak meminta penghapusan akun dan seluruh data terkait.',
        'Anda berhak mengakses riwayat data prediksi Anda kapan saja.',
        'Ajukan permintaan penghapusan data kepada pengelola melalui halaman Tentang dan kontak.',
      ],
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Kebijakan privasi')),
      body: AppPage(
        children: [
          const AppNote(
            message:
                'RumahPoint berkomitmen melindungi privasi Anda. '
                'Kami tidak menjual data pribadi kepada pihak ketiga manapun.',
            tone: AppNoteTone.info,
          ),
          for (final section in _sections) ...[
            SectionHeader(title: section.title),
            for (final item in section.items)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: SelectableText(
                  item,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: tone.textMuted,
                    height: 1.7,
                  ),
                ),
              ),
          ],
          const SizedBox(height: 12),
          AppButton(
            label: 'Hubungi pengelola',
            icon: Icons.help_outline_rounded,
            variant: AppButtonVariant.outline,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ContactUsScreen()),
            ),
          ),
          const SizedBox(height: 32),
          Text(
            'RumahPoint v1.0.0 © 2026 Kelompok 5 PBL Polinema',
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
          ),
        ],
      ),
    );
  }
}

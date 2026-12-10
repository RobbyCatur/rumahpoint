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
        'Username, alamat email, dan kode verifikasi sementara saat pendaftaran atau atur ulang sandi, serta pengenal akun Google saat Anda masuk lewat Google Sign-In.',
        'Parameter properti yang Anda masukkan (luas, kamar, kondisi, lokasi, atau budget) dan hasil estimasinya.',
        'Lokasi perkiraan perangkat (opsional, atas izin Anda) untuk mendeteksi kabupaten/kota otomatis pada form prediksi harga.',
        'Foto profil lokal yang Anda pilih dari galeri atau kamera (opsional), serta informasi sesi autentikasi (perangkat dan alamat IP yang dicatat server untuk keamanan akun).',
      ],
    ),
    (
      title: 'Cara Kami Menyimpan Data',
      items: [
        'Riwayat prediksi dan foto profil disimpan secara lokal di perangkat Anda.',
        'Kredensial login (token JWT) disimpan di secure storage yang terenkripsi.',
        'Kata sandi disimpan di server dalam bentuk hash yang aman, tidak pernah dalam teks biasa.',
      ],
    ),
    (
      title: 'Penggunaan & Pembagian Data',
      items: [
        'Parameter properti dikirim ke server prediksi untuk menghitung estimasi harga maupun rekomendasi budget. Model dilatih dari dataset properti yang dikelola tim.',
        'Lokasi GPS hanya digunakan secara lokal untuk mencocokkan kabupaten/kota pada form dan tidak disimpan sebagai pelacakan lokasi.',
        'Data tidak dijual atau dibagikan kepada pihak komersial ketiga; informasi agregat tanpa identitas dapat digunakan untuk keperluan riset akademik Polinema.',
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
        'Anda berhak meminta penghapusan akun dan seluruh data terkait di server.',
        'Anda berhak mengakses dan menghapus riwayat prediksi lokal Anda kapan saja.',
        'Ajukan permintaan bantuan atau penghapusan akun melalui saluran resmi proyek (repositori GitHub / laporan masalah) di halaman Tentang dan kontak.',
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
          Text(
            'Terakhir diperbarui Desember 2026',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
          ),
          const SizedBox(height: 12),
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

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
        'Nama, alamat email, dan kode verifikasi saat Anda mendaftar atau mengatur ulang sandi, serta informasi akun Google saat Anda masuk dengan Google.',
        'Data properti yang Anda masukkan (luas, jumlah kamar, kondisi, lokasi, atau budget) dan hasil estimasinya.',
        'Lokasi perkiraan perangkat (opsional, dengan izin Anda) untuk membantu memilih kabupaten atau kota pada formulir.',
        'Foto profil yang Anda pilih dari galeri atau kamera (opsional), serta daftar perangkat yang masuk ke akun Anda untuk menjaga keamanan.',
      ],
    ),
    (
      title: 'Cara Kami Menyimpan Data',
      items: [
        'Riwayat prediksi dan foto profil disimpan di perangkat Anda.',
        'Informasi masuk akun disimpan dengan aman di penyimpanan khusus aplikasi.',
        'Kata sandi disimpan dengan perlindungan aman dan tidak disimpan sebagai teks biasa.',
      ],
    ),
    (
      title: 'Penggunaan & Pembagian Data',
      items: [
        'Data properti dikirim untuk menghitung perkiraan harga atau pilihan sesuai budget.',
        'Lokasi perangkat hanya digunakan untuk membantu memilih kabupaten atau kota, dan tidak disimpan sebagai riwayat perjalanan.',
        'Data tidak dijual atau dibagikan kepada pihak komersial ketiga; informasi agregat tanpa identitas dapat digunakan untuk keperluan riset akademik Polinema.',
      ],
    ),
    (
      title: 'Keamanan Data',
      items: [
        'Komunikasi data antara aplikasi dan layanan RumahPoint dilindungi.',
        'Sesi akun disimpan di perangkat. Anda perlu masuk kembali jika sesi berakhir.',
        'Anda dapat menghapus riwayat lokal melalui tombol Hapus semua riwayat pada halaman Riwayat.',
      ],
    ),
    (
      title: 'Hak Pengguna',
      items: [
        'Anda berhak meminta penghapusan akun dan seluruh data terkait di server.',
        'Anda berhak mengakses dan menghapus riwayat prediksi lokal Anda kapan saja.',
        'Ajukan permintaan bantuan atau penghapusan akun melalui halaman bantuan atau kontak pengelola.',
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

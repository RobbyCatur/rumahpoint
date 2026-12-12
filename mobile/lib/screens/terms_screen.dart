import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';
import '../features/user/presentation/screens/contact_us_screen.dart';

class TermsScreen extends StatelessWidget {
  const TermsScreen({super.key});

  static const _sections = [
    (
      title: 'Penerimaan Syarat',
      body:
          'Dengan menggunakan aplikasi RumahPoint, Anda menyatakan telah membaca, memahami, '
          'dan menyetujui seluruh syarat dan ketentuan yang tercantum di sini. '
          'Jika Anda tidak menyetujui sebagian atau seluruh ketentuan, harap hentikan penggunaan aplikasi.',
    ),
    (
      title: 'Deskripsi Layanan',
      body:
          'RumahPoint adalah aplikasi estimasi harga properti berbasis Machine Learning yang dikembangkan '
          'sebagai proyek akademik (PBL TI Polinema Semester 5). '
          'Aplikasi menyediakan layanan akun pengguna, estimasi harga properti, rekomendasi properti sesuai budget, '
          'klasifikasi kategori harga (Murah/Mahal), serta riwayat prediksi yang tersimpan di perangkat.',
    ),
    (
      title: 'Penggunaan yang Diizinkan',
      body:
          'Layanan RumahPoint hanya boleh digunakan untuk keperluan referensi pribadi dan non-komersial. '
          'Pengguna dilarang (a) mereproduksi atau mendistribusikan konten aplikasi tanpa izin tertulis; '
          '(b) melakukan reverse engineering terhadap model prediksi; '
          '(c) menggunakan layanan untuk tujuan yang melanggar hukum yang berlaku di Indonesia.',
    ),
    (
      title: 'Batasan Tanggung Jawab',
      body:
          'Hasil prediksi yang dihasilkan RumahPoint bersifat estimasi berdasarkan data historis dan '
          'tidak menjamin keakuratan harga aktual di pasar. '
          'Tim pengembang tidak bertanggung jawab atas keputusan investasi atau transaksi properti '
          'yang dibuat berdasarkan hasil prediksi aplikasi ini.',
    ),
    (
      title: 'Perubahan Layanan',
      body:
          'Tim pengembang berhak mengubah, menangguhkan, atau menghentikan layanan sewaktu-waktu '
          'tanpa pemberitahuan sebelumnya. '
          'Perubahan pada syarat dan ketentuan ini akan diumumkan melalui pembaruan aplikasi.',
    ),
    (
      title: 'Hukum yang Berlaku',
      body:
          'Syarat dan ketentuan ini tunduk pada hukum yang berlaku di Republik Indonesia. '
          'Segala sengketa yang timbul akan diselesaikan secara musyawarah. '
          'Jika tidak tercapai kesepakatan, penyelesaian mengacu pada ketentuan hukum Indonesia.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Syarat dan ketentuan')),
      body: AppPage(
        children: [
          Text(
            'Terakhir diperbarui Desember 2026',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
          ),
          for (final section in _sections) ...[
            SectionHeader(title: section.title),
            SelectableText(
              section.body,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: tone.textMuted,
                height: 1.7,
              ),
            ),
          ],
          const SizedBox(height: 24),
          AppButton(
            label: 'Pertanyaan tentang ketentuan',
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

import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class DisclaimerScreen extends StatelessWidget {
  const DisclaimerScreen({super.key});

  static const _sections = [
    (
      title: 'Tentang Perkiraan Harga',
      body:
          'RumahPoint menggunakan pola dari puluhan ribu data properti di berbagai kabupaten dan kota di Indonesia '
          'untuk menghitung perkiraan harga. Tingkat ketepatan berbeda-beda menurut wilayah. '
          'Hasil dapat meleset karena faktor seperti akses jalan, renovasi, dan karakteristik lokal '
          'lainnya mungkin tidak tercakup sepenuhnya dalam data. Wilayah dengan data historis yang terbatas '
          'akan ditandai agar Anda lebih berhati-hati.',
    ),
    (
      title: 'Keterbatasan Geografis',
      body:
          'Data historis tersebar di berbagai kabupaten dan kota secara tidak merata. '
          'Wilayah dengan data terbatas ditandai dengan peringatan saat hasil ditampilkan. '
          'Perkiraan untuk wilayah yang sangat berbeda dari data tersedia dapat kurang sesuai '
          'dengan harga pasar.',
    ),
    (
      title: 'Dinamika Pasar Properti',
      body:
          'Harga properti bersifat sangat dinamis dan dipengaruhi kondisi ekonomi makro, '
          'kebijakan pemerintah (BI Rate, subsidi KPR), sentimen pasar, dan faktor musiman. '
          'RumahPoint menggunakan data harga yang sudah ada dan tidak memprediksi pergerakan harga di masa depan.',
    ),
    (
      title: 'Bukan Penilai Resmi (KJPP)',
      body:
          'Penilaian resmi properti untuk keperluan KPR, sengketa hukum, atau keperluan perpajakan '
          'harus dilakukan oleh Kantor Jasa Penilai Publik (KJPP) yang berizin dari Kemenkeu RI. '
          'RumahPoint tidak dapat menggantikan fungsi KJPP dan tidak memiliki kewenangan hukum '
          'sebagai lembaga penilai.',
    ),
    (
      title: 'Konteks Akademik',
      body:
          'RumahPoint dikembangkan sebagai proyek berbasis masalah (PBL) mahasiswa Teknologi Informasi '
          'Polinema Semester 5. Aplikasi ini bersifat non-komersial dan merupakan karya ilmiah '
          'untuk keperluan pembelajaran. Pengembang tidak bertanggung jawab atas kerugian yang '
          'timbul akibat penggunaan hasil prediksi ini.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Disclaimer estimasi')),
      body: AppPage(
        children: [
          const AppNote(
            message:
                'Hasil estimasi dari RumahPoint adalah alat bantu analisis, '
                'bukan penilaian resmi yang diakui secara hukum. '
                'Jangan jadikan satu-satunya dasar keputusan transaksi properti.',
            tone: AppNoteTone.warning,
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
          const SectionHeader(title: 'Panduan penggunaan yang bijak'),
          for (final tip in const [
            'Gunakan sebagai referensi awal sebelum survei lapangan.',
            'Bandingkan hasil dengan listing di platform properti lain.',
            'Konsultasikan dengan agen properti berpengalaman untuk keputusan final.',
            'Lakukan due diligence dan cek legalitas dokumen properti.',
          ])
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '•  ',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: tone.accent,
                      fontWeight: FontWeight.w700,
                      height: 1.6,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      tip,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: tone.textMuted,
                        height: 1.6,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 32),
          Text(
            'RumahPoint v1.0.1 © 2026 PBL TI Polinema',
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

import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class DisclaimerScreen extends StatelessWidget {
  const DisclaimerScreen({super.key});

  static const _sections = [
    (
      title: 'Tentang Model Prediksi',
      body:
          'RumahPoint menggunakan algoritma Random Forest yang dilatih dengan 64.483 data '
          'properti dari 403 kabupaten/kota di Indonesia. Model ini memiliki nilai R² (koefisien determinasi) '
          'sebesar 0,514, artinya sekitar 51% variasi harga dapat dijelaskan oleh model. '
          'Sisa 49% dipengaruhi faktor yang belum tercakup dalam dataset seperti kondisi fisik '
          'bangunan, akses jalan, dan faktor lokal spesifik. '
          'Angka tersebut rata-rata seluruh wilayah: pada kabupaten/kota yang data latihnya masih sedikit, '
          'galat estimasi membesar dan aplikasi menandainya dengan peringatan. '
          'Batas estimasi yang sama juga berlaku pada fitur Cari dari budget, yang menyusun perkiraan spesifikasi rumah dari profil data historis kota.',
    ),
    (
      title: 'Keterbatasan Geografis',
      body:
          'Dataset pelatihan tersebar di 403 kabupaten/kota dengan kepadatan yang tidak merata. '
          'Wilayah yang jumlah data latihnya belum cukup ditandai dengan peringatan saat prediksi. '
          'Estimasi untuk properti di luar wilayah yang pernah dilatih, atau di kecamatan yang sangat spesifik, '
          'mungkin kurang akurat karena model melakukan ekstrapolasi di luar distribusi data latih.',
    ),
    (
      title: 'Dinamika Pasar Properti',
      body:
          'Harga properti bersifat sangat dinamis dan dipengaruhi kondisi ekonomi makro, '
          'kebijakan pemerintah (BI Rate, subsidi KPR), sentiment pasar, dan faktor musiman. '
          'Model kami dilatih pada data historis dan tidak memprediksi pergerakan harga di masa depan.',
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
                'bukan penilaian resmi (appraisal) yang diakui secara hukum. '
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

import 'package:flutter/material.dart';

import '../domain/tutorial_page.dart';

/// Satu langkah panduan yang ditampilkan sebagai kartu popup.
class TutorialStep {
  const TutorialStep({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;
}

/// Panduan singkat untuk fitur utama tiap halaman.
const tutorialContent = <TutorialPage, List<TutorialStep>>{
  TutorialPage.beranda: [
    TutorialStep(
      icon: Icons.account_balance_wallet_outlined,
      title: 'Cari sesuai budget',
      message:
          'Buka kartu Cari sesuai budget, lalu isi budget dan lokasi. '
          'Tambahkan luas atau jumlah kamar jika sudah punya spesifikasi '
          'rumah yang diinginkan.',
    ),
    TutorialStep(
      icon: Icons.calculate_outlined,
      title: 'Prediksi harga properti',
      message:
          'Buka kartu Prediksi harga untuk menghitung estimasi berdasarkan '
          'luas tanah, luas bangunan, kamar, kondisi, dan lokasi rumah.',
    ),
    TutorialStep(
      icon: Icons.history_rounded,
      title: 'Buka hasil sebelumnya',
      message:
          'Beranda menampilkan prediksi harga terakhir. Buka halaman Riwayat '
          'untuk mencari hasil sebelumnya dan membagikan detailnya.',
    ),
  ],
  TutorialPage.riwayat: [
    TutorialStep(
      icon: Icons.history_rounded,
      title: 'Riwayat tersimpan otomatis',
      message:
          'Setiap hasil prediksi masuk ke sini. Ketuk kartu untuk membuka '
          'kembali detailnya kapan saja.',
    ),
    TutorialStep(
      icon: Icons.filter_alt_outlined,
      title: 'Saring dengan satu tombol',
      message:
          'Tombol Filter membantumu menyaring berdasarkan kategori, lokasi '
          'yang pernah dicari, dan rentang tanggal.',
    ),
    TutorialStep(
      icon: Icons.search_rounded,
      title: 'Cari lebih cepat',
      message:
          'Gunakan kolom pencarian untuk menemukan riwayat lokasi tertentu '
          'tanpa menggulir daftar.',
    ),
  ],
  TutorialPage.profil: [
    TutorialStep(
      icon: Icons.person_outline_rounded,
      title: 'Kelola akun',
      message:
          'Buka Informasi pribadi untuk melihat data akun, mengganti foto, '
          'dan memperbarui sandi.',
    ),
    TutorialStep(
      icon: Icons.location_city_rounded,
      title: 'Atur wilayah default',
      message:
          'Preferensi wilayah mengisi lokasi awal pada form prediksi dan '
          'budget. Pilih wilayah yang paling sering kamu gunakan.',
    ),
    TutorialStep(
      icon: Icons.help_outline_rounded,
      title: 'Bantuan dan panduan',
      message:
          'Buka Bantuan dan ketentuan untuk membaca pertanyaan umum dan '
          'kebijakan aplikasi. Putar ulang tutorial lewat Panduan aplikasi.',
    ),
  ],
};

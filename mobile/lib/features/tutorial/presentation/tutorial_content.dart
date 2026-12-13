import 'package:flutter/material.dart';

import '../domain/tutorial_page.dart';
import '../domain/tutorial_target.dart';

/// Satu langkah panduan. `target` menentukan widget mana yang disorot dan
/// dijadikan patokan posisi kartu panduan.
class TutorialStep {
  const TutorialStep({
    required this.icon,
    required this.title,
    required this.message,
    required this.target,
  });

  final IconData icon;
  final String title;
  final String message;
  final TutorialTarget target;
}

/// Panduan singkat untuk fitur utama tiap halaman.
///
/// Urutan langkah mengikuti urutan widget di layar (atas → bawah) supaya
/// auto-scroll panduan bergerak searah, tidak melompat bolak-balik.
const tutorialContent = <TutorialPage, List<TutorialStep>>{
  TutorialPage.beranda: [
    TutorialStep(
      icon: Icons.payments_outlined,
      title: 'Cari rumah dari budget',
      message:
          'Buka menu ini, lalu isi budget dan lokasi. Aplikasi menyarankan '
          'spesifikasi rumah yang masuk anggaranmu.',
      target: TutorialTarget.kartuBudget,
    ),
    TutorialStep(
      icon: Icons.home_work_outlined,
      title: 'Prediksi harga rumah',
      message:
          'Punya rumah incaran? Isi luas tanah, luas bangunan, jumlah kamar, '
          'kondisi, dan lokasi untuk melihat estimasi harganya.',
      target: TutorialTarget.kartuPrediksi,
    ),
    TutorialStep(
      icon: Icons.history_rounded,
      title: 'Lihat hasil terakhir',
      message:
          'Tiga perhitungan terbaru (cek harga maupun rekomendasi budget) '
          'muncul di sini. Buka Riwayat untuk menyaring dan membagikan hasil '
          'lama.',
      target: TutorialTarget.riwayatTerbaru,
    ),
  ],
  TutorialPage.riwayat: [
    TutorialStep(
      icon: Icons.search_rounded,
      title: 'Cari lebih cepat',
      message:
          'Ketik nama lokasi untuk menyaring riwayat tanpa menggulir daftar.',
      target: TutorialTarget.riwayatCari,
    ),
    TutorialStep(
      icon: Icons.filter_alt_outlined,
      title: 'Saring dengan satu tombol',
      message:
          'Tombol Filter menyaring berdasarkan kategori, lokasi yang pernah '
          'dicari, dan rentang tanggal.',
      target: TutorialTarget.riwayatFilter,
    ),
    TutorialStep(
      icon: Icons.history_rounded,
      title: 'Buka lagi hasil lama',
      message:
          'Setiap estimasi tersimpan otomatis. Ketuk kartu untuk membuka '
          'detailnya, atau ikon bagikan untuk mengirim gambarnya.',
      target: TutorialTarget.riwayatKartu,
    ),
  ],
  TutorialPage.profil: [
    TutorialStep(
      icon: Icons.person_outline_rounded,
      title: 'Kelola profil',
      message:
          'Ketuk kartu profil di atas untuk melihat data akun, mengganti '
          'foto, dan memperbarui sandi.',
      target: TutorialTarget.profilInfoPribadi,
    ),
    TutorialStep(
      icon: Icons.settings_outlined,
      title: 'Atur tema dan GPS',
      message:
          'Buka ikon pengaturan di kanan atas untuk mengganti tema aplikasi '
          'dan mengatur prioritas lokasi GPS.',
      target: TutorialTarget.profilPengaturan,
    ),
    TutorialStep(
      icon: Icons.help_outline_rounded,
      title: 'Lihat bantuan dan kebijakan',
      message:
          'Pilih menu di bagian Bantuan atau Ketentuan untuk membaca '
          'pertanyaan umum, kontak, dan kebijakan aplikasi.',
      target: TutorialTarget.profilBantuan,
    ),
  ],
};

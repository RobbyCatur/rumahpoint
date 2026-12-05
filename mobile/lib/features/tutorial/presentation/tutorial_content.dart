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
      icon: Icons.location_on_outlined,
      title: 'Tentukan lokasi',
      message:
          'Pilih provinsi lalu kabupaten/kota, atau tekan “Gunakan Lokasi '
          'Saat Ini” agar wilayahmu terisi otomatis dari GPS.',
      target: TutorialTarget.formWilayah,
    ),
    TutorialStep(
      icon: Icons.tune_rounded,
      title: 'Isi detail properti',
      message:
          'Geser atau ketik langsung luas tanah, luas bangunan, jumlah kamar, '
          'dan kondisi rumah. Semuanya bisa diubah kapan saja.',
      target: TutorialTarget.luasTanah,
    ),
    TutorialStep(
      icon: Icons.calculate_outlined,
      title: 'Hitung valuasi',
      message:
          'Tekan tombol ini untuk melihat estimasi harga, rentang ±25%, dan '
          'kategori Murah/Mahal.',
      target: TutorialTarget.tombolHitung,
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
          'Setiap prediksi tersimpan otomatis. Ketuk kartu untuk membuka '
          'detailnya, atau ikon bagikan untuk mengirim gambarnya.',
      target: TutorialTarget.riwayatKartu,
    ),
  ],
  TutorialPage.profil: [
    TutorialStep(
      icon: Icons.person_outline_rounded,
      title: 'Kelola akun',
      message:
          'Di sini kamu bisa melihat data akun dan mengatur keamanan sandi.',
      target: TutorialTarget.profilInfoPribadi,
    ),
    TutorialStep(
      icon: Icons.tips_and_updates_outlined,
      title: 'Putar ulang panduan',
      message:
          'Panduan tiap halaman bisa diputar lagi kapan saja lewat menu ini.',
      target: TutorialTarget.profilPanduan,
    ),
    TutorialStep(
      icon: Icons.help_outline_rounded,
      title: 'Bantuan & regulasi',
      message:
          'Baca FAQ, ketentuan layanan, dan penjelasan batas akurasi model.',
      target: TutorialTarget.profilBantuan,
    ),
  ],
};

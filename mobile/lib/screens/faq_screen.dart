import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _faqs = [
    (
      q: 'Bagaimana cara kerja prediksi harga di RumahPoint?',
      a:
          'RumahPoint menganalisis 64.483 data properti dari 403 kabupaten atau kota di Indonesia. '
          'Anda cukup mengisi data seperti luas tanah, luas bangunan, jumlah kamar, dan lokasi, lalu sistem akan memberikan estimasi harga beserta kategori Murah/Mahal secara otomatis.',
    ),
    (
      q: 'Seberapa akurat hasil prediksi harga properti?',
      a:
          'Ketepatan dapat berbeda-beda menurut kabupaten atau kota. Pada wilayah yang data historisnya masih sedikit, perkiraan bisa meleset lebih jauh dan aplikasi akan menampilkan peringatan. '
          'Hasil prediksi bersifat perkiraan dan tidak menggantikan penilaian profesional dari penilai properti berizin. '
          'Gunakan hasil ini sebagai referensi awal sebelum melakukan survei lapangan.',
    ),
    (
      q: 'Kota apa saja yang didukung oleh RumahPoint?',
      a:
          'Data tersedia untuk 403 kabupaten atau kota. Formulir menampilkan 515 wilayah di Indonesia; wilayah yang datanya masih terbatas tetap bisa dihitung, tetapi hasilnya akan diberi peringatan. '
          'Kami akan terus menambah data untuk lebih banyak kota di Indonesia.',
    ),
    (
      q: 'Apakah data properti yang saya masukkan tersimpan?',
      a:
          'Riwayat prediksi Anda disimpan secara lokal di perangkat Anda. '
          'Data properti dikirim untuk menghitung perkiraan. '
          'Anda dapat menghapusnya melalui tombol Hapus semua riwayat pada halaman Riwayat.',
    ),
    (
      q: 'Apa perbedaan kategori "Murah" dan "Mahal"?',
      a:
          'Kategori ditentukan berdasarkan median harga properti per kota. '
          'Properti dengan estimasi harga di atas median kota tersebut dikategorikan "Mahal", '
          'sedangkan yang di bawah median dikategorikan "Murah". '
          'Batas Murah atau Mahal dapat berubah ketika data properti diperbarui.',
    ),
    (
      q: 'Bagaimana cara mencari rumah sesuai budget?',
      a:
          'Buka Cari sesuai budget dari Beranda, lalu isi budget dan lokasi. '
          'Tanpa detail tambahan, aplikasi menyarankan tiga pilihan spesifikasi rumah '
          'yang mendekati budget berdasarkan data kota. '
          'Jika luas atau jumlah kamar diisi, aplikasi menghitung estimasi '
          'untuk spesifikasi tersebut dan menampilkan selisihnya dengan budget. '
          'Nilai yang belum diisi dilengkapi dari nilai tipikal kota. '
          'Rekomendasi ini berupa perkiraan spesifikasi rumah.',
    ),
    (
      q: 'Bagaimana cara membuat akun atau masuk ke RumahPoint?',
      a:
          'Anda dapat mendaftar dengan username, alamat email, dan kata sandi (minimal 8 karakter), '
          'lalu memasukkan kode verifikasi 6 digit yang dikirim ke email Anda. '
          'Pada aplikasi Android, Anda juga bisa masuk menggunakan akun Google melalui tombol Masuk dengan Google.',
    ),
    (
      q: 'Bagaimana jika saya lupa kata sandi atau masuk dengan Google?',
      a:
          'Gunakan tombol Lupa kata sandi? di layar masuk untuk meminta kode atur ulang ke email dan menyetel sandi baru. '
          'Fitur Ganti sandi di Informasi pribadi berlaku bagi akun email dan kata sandi; setelah sandi diubah, akun akan keluar dari perangkat lain secara otomatis. '
          'Akun yang masuk melalui Google dapat memakai fitur Lupa kata sandi jika ingin menambahkan kata sandi.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Pertanyaan umum')),
      body: AppPage(
        children: [
          for (final item in _faqs)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: AppCard(
                padding: EdgeInsets.zero,
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  title: Text(
                    item.q,
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(color: tone.text),
                  ),
                  children: [
                    Text(
                      item.a,
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: tone.textMuted,
                        height: 1.7,
                      ),
                    ),
                  ],
                ),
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

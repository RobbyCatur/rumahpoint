import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _faqs = [
    (
      q: 'Bagaimana cara kerja prediksi harga di RumahPoint?',
      a:
          'RumahPoint mengolah 64.483 data properti dari 403 kabupaten atau kota di Indonesia. '
          'Anda cukup mengisi lokasi, luas tanah, luas bangunan, jumlah kamar tidur, dan kamar mandi, '
          'lalu sistem menghitung estimasi harga, kisaran indikasi ±25%, serta kategori Murah atau Mahal secara otomatis.',
    ),
    (
      q: 'Dari mana sumber data properti di RumahPoint?',
      a:
          'Data dihimpun dari 64.650 catatan awal yang berasal dari 6 sumber publik '
          '(dataset komersial Kaggle FLUS, 99.co, rumah123, Pinhome, uas-properti, dan ColectDataRumah), '
          'lalu dibersihkan menjadi 64.483 data siap pakai. '
          'Rincian sumber data, pembersihan, dan pengujian dapat dilihat di https://rumahpoint.soraven.web.id/dokumentasi.',
    ),
    (
      q: 'Seberapa akurat hasil prediksi harga properti?',
      a:
          'Ketepatan perkiraan berbeda-beda di setiap kabupaten atau kota. '
          'Di wilayah dengan data riwayat yang memadai, sebagian besar perkiraan berada dekat dengan harga pasar, '
          'sedangkan di wilayah yang datanya terbatas atau belum tersedia, perkiraan bisa meleset lebih jauh dan aplikasi akan menampilkan peringatan. '
          'Rincian hasil pengujian tersedia di https://rumahpoint.soraven.web.id/dokumentasi. '
          'Hasil prediksi bersifat referensi awal sebelum survei lapangan dan tidak menggantikan penilaian profesional dari penilai properti berizin.',
    ),
    (
      q: 'Kota apa saja yang didukung oleh RumahPoint?',
      a:
          'Formulir menyediakan 515 kabupaten atau kota di 34 provinsi. '
          'Sebanyak 118 wilayah memiliki minimal 100 data sehingga dapat dihitung tanpa peringatan, '
          '285 wilayah memiliki data terbatas (1–99 data), dan 112 wilayah belum memiliki data historis. '
          'Wilayah dengan data di bawah 100 tetap bisa dihitung, tetapi hasilnya disertai peringatan.',
    ),
    (
      q: 'Apa perbedaan kategori "Murah" dan "Mahal"?',
      a:
          'Kategori ditentukan berdasarkan nilai tengah (median) harga properti per kota. '
          'Properti dengan estimasi sama dengan atau di atas median kota dikategorikan "Mahal", '
          'sedangkan yang di bawah median dikategorikan "Murah". '
          'Batas ini dapat berubah ketika data properti diperbarui.',
    ),
    (
      q: 'Bagaimana cara menggunakan fitur Cari dari budget?',
      a:
          'Buka menu Cari dari budget di Beranda, lalu isi budget dan lokasi. '
          'Tanpa detail tambahan, aplikasi menyarankan hingga tiga pilihan spesifikasi rumah '
          'yang mendekati budget berdasarkan data kota. '
          'Jika luas atau jumlah kamar diisi, aplikasi menghitung perkiraan untuk spesifikasi tersebut '
          'dan menampilkan selisihnya dengan budget, sedangkan kolom kosong dilengkapi dari nilai tipikal kota. '
          'Hasil pencarian juga tersimpan otomatis di Riwayat.',
    ),
    (
      q: 'Apakah data dan riwayat saya tersimpan?',
      a:
          'Riwayat cek harga dan Cari dari budget disimpan di perangkat per akun serta disinkronkan ke server akun Anda '
          'agar tetap tersedia saat masuk di perangkat lain. '
          'Anda dapat menghapus riwayat melalui tombol Hapus semua riwayat di halaman Riwayat. '
          'Untuk membersihkan cache memori dan draf formulir lokal tanpa menghapus riwayat atau keluar dari akun, '
          'gunakan menu Hapus cache di Pengaturan.',
    ),
    (
      q: 'Bisakah hasil perhitungan dibagikan?',
      a:
          'Bisa. Gunakan tombol Bagikan hasil di halaman Hasil estimasi atau ikon bagikan pada kartu Riwayat '
          'untuk membuat kartu ringkasan bergambar, lalu bagikan ke aplikasi lain, simpan ke galeri (Android), atau unduh gambar (web).',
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
          'Fitur Ganti sandi di Informasi pribadi berlaku bagi akun email dan kata sandi; '
          'setelah sandi diubah, akun akan keluar dari semua perangkat termasuk perangkat yang sedang digunakan. '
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

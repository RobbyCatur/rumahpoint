import 'package:flutter/material.dart';

import '../core/ui/app_widgets.dart';
import '../theme.dart';

class FaqScreen extends StatelessWidget {
  const FaqScreen({super.key});

  static const _faqs = [
    (
      q: 'Bagaimana cara kerja prediksi harga di RumahPoint?',
      a:
          'RumahPoint menghitung perkiraan harga dari puluhan ribu contoh data properti '
          'di berbagai kabupaten dan kota di Indonesia. Anda cukup mengisi Lokasi properti, '
          'Luas tanah, Luas bangunan, Kamar tidur, dan Kamar mandi, lalu aplikasi menampilkan '
          'perkiraan harga, rentang perkiraan, serta tanda apakah harganya tergolong '
          'Murah (Di bawah median) atau Mahal (Di atas median) di kota tersebut.',
    ),
    (
      q: 'Dari mana sumber data properti di RumahPoint?',
      a:
          'Data dihimpun dari berbagai portal iklan properti Indonesia seperti 99.co, '
          'Rumah123, dan Pinhome, serta kumpulan data properti terbuka, lalu disaring agar '
          'data yang tidak wajar tidak ikut dihitung. Rincian sumber data, pembersihan, dan '
          'pengujian dapat dilihat di https://rumahpoint.soraven.web.id/dokumentasi.',
    ),
    (
      q: 'Seberapa akurat hasil prediksi harga properti?',
      a:
          'Ketepatan perkiraan berbeda-beda di setiap daerah. Perkiraan cenderung lebih stabil '
          'di wilayah dengan banyak contoh data properti, namun tetap bisa berbeda cukup jauh '
          'dari harga transaksi nyata. Di wilayah yang contoh datanya masih sedikit atau belum '
          'tersedia, aplikasi akan menampilkan peringatan. Rincian hasil pengujian tersedia di '
          'https://rumahpoint.soraven.web.id/dokumentasi. Gunakan hasil ini sebagai gambaran '
          'awal sebelum survei lapangan, bukan pengganti penilai properti resmi.',
    ),
    (
      q: 'Kota apa saja yang didukung oleh RumahPoint?',
      a:
          'Seluruh kabupaten dan kota di Indonesia tersedia di daftar pilihan lokasi. Namun, '
          'jumlah contoh data di tiap wilayah berbeda-beda; daerah yang datanya masih terbatas '
          'atau belum tersedia akan ditandai ikon info dan peringatan saat dipilih maupun '
          'pada halaman hasil.',
    ),
    (
      q: 'Apa perbedaan kategori "Murah" dan "Mahal"?',
      a:
          'Kategori membandingkan perkiraan harga rumah dengan patokan harga tengah di kota '
          'yang sama, bukan rata-rata nasional. Harga yang tergolong rendah di kotanya '
          'ditandai Murah (Di bawah median), sedangkan yang tinggi ditandai Mahal (Di atas '
          'median). Batas ini mengikuti pembaruan data properti.',
    ),
    (
      q: 'Bagaimana cara menggunakan fitur Cari dari budget?',
      a:
          'Buka menu Cari dari budget di Beranda, lalu isi anggaran dan lokasi. Jika bagian '
          'Detail properti (Opsional) dikosongkan, aplikasi menyarankan hingga tiga contoh '
          'ukuran rumah yang paling mendekati anggaran Anda. Jika sebagian detail diisi, kolom '
          'yang kosong dilengkapi dari perkiraan umum wilayah tersebut lalu ditampilkan '
          'selisihnya terhadap anggaran. Pilihan yang paling mendekati anggaran tersimpan '
          'otomatis di Riwayat.',
    ),
    (
      q: 'Apakah data dan riwayat saya tersimpan?',
      a:
          'Riwayat cek harga dan Cari dari budget tersimpan per akun di perangkat dan '
          'terhubung dengan akun Anda. Untuk menghapus seluruh riwayat, ketuk ikon tempat '
          'sampah di pojok kanan atas halaman Riwayat. Jika hanya ingin membersihkan data '
          'sementara gambar, wilayah, dan isian formulir yang belum dihitung tanpa menghapus '
          'riwayat atau keluar dari akun, gunakan menu Hapus cache di Pengaturan.',
    ),
    (
      q: 'Bisakah hasil perhitungan dibagikan?',
      a:
          'Bisa. Ketuk tombol Bagikan hasil di halaman Hasil estimasi, atau ketuk ikon '
          'bagikan pada kartu di halaman Riwayat (termasuk untuk hasil Cari dari budget). '
          'Anda bisa mengirim kartu bergambar ke aplikasi lain, menyimpannya ke galeri '
          '(Android), atau mengunduhnya (web).',
    ),
    (
      q: 'Bagaimana cara membuat akun atau masuk ke RumahPoint?',
      a:
          'Anda dapat mendaftar dengan nama pengguna (username), alamat email, dan kata sandi '
          'minimal 8 karakter, lalu memasukkan kode verifikasi 6 digit yang dikirim ke email '
          'Anda. Pada aplikasi Android, Anda juga bisa masuk memakai akun Google melalui '
          'tombol Masuk dengan Google di tab Masuk.',
    ),
    (
      q: 'Bagaimana jika saya lupa kata sandi atau masuk dengan Google?',
      a:
          'Gunakan tombol Lupa kata sandi? di layar masuk untuk meminta kode atur ulang ke '
          'email dan menyetel sandi baru (bila tidak bisa mengakses email, gunakan opsi Tidak '
          'bisa akses email? di layar tersebut). Fitur Ganti sandi dapat dibuka dengan mengetuk '
          'kartu profil di bagian atas halaman Profil; setelah sandi diubah, akun akan keluar '
          'dari semua perangkat termasuk perangkat ini. Akun yang masuk lewat Google juga bisa '
          'memakai Lupa kata sandi? untuk menambahkan kata sandi.',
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

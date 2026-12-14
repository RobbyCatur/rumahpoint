/// Teks pendamping & nama berkas untuk fitur "Bagikan hasil prediksi".
///
/// Murni Dart (tanpa Flutter/plugin) supaya bisa diuji langsung dan dipakai
/// lapisan data (share_plus/gal) maupun presentation (kartu gambar).
library;

import '../../../core/format.dart';
import 'entities/prediction.dart';

/// Label lokasi yang sama dengan yang ditampilkan di kartu riwayat.
String predictionLocationLabel(Prediction p) =>
    p.provinsi.isEmpty ? p.lokasi : '${p.lokasi}, ${p.provinsi}';

/// Judul/subjek (dipakai sebagai subject email & judul share sheet).
String shareSubject(Prediction p) =>
    'Estimasi harga properti ${predictionLocationLabel(p)}';

/// Caption teks yang ikut terkirim bersama gambar.
///
/// Berguna untuk aplikasi yang hanya menerima teks (SMS, sebagian email) dan
/// sebagai ringkasan saat gambar tidak dirender.
String shareCaption(Prediction p) {
  final baris = <String>[
    'Estimasi RumahPoint: ${predictionLocationLabel(p)}',
    '',
    'Perkiraan harga: ${formatRupiah(p.estimasiHarga)}',
    if (p.dariBudget && p.budget != null)
      'Dari budget ${formatRupiah(p.budget!)}',
    if (p.rentangBawah.isNotEmpty && p.rentangAtas.isNotEmpty)
      'Rentang ±25%: ${p.rentangBawah} sampai ${p.rentangAtas}',
    'Kategori: ${p.kategori} (keyakinan model ${formatPersen(p.confidence)})',
    '',
    'Luas tanah ${formatLuas(p.luasM2)} m² · '
        'Bangunan ${formatLuas(p.luasBangunan)} m²',
    '${p.jumlahKamar} kamar tidur · ${p.jumlahKamarMandi} kamar mandi · '
        '${p.kondisi}',
    '',
    'Perkiraan dari data historis, bukan penilaian resmi.',
    'rumahpoint.soraven.web.id',
  ];
  return baris.join('\n');
}

/// Nama berkas gambar hasil prediksi, mis.
/// `rumahpoint-jakarta-selatan-dki-jakarta-20250912-1045.png`.
///
/// [waktu] bisa diisi untuk membuat nama unik saat membagikan hasil lama.
String shareFileName(Prediction p, {DateTime? waktu}) {
  final t = waktu ?? p.createdAt;
  final cap =
      '${t.year}${_duaDigit(t.month)}${_duaDigit(t.day)}'
      '-${_duaDigit(t.hour)}${_duaDigit(t.minute)}';
  return 'rumahpoint-${_slug(predictionLocationLabel(p))}-$cap.png';
}

/// Nama berkas tanpa ekstensi (dipakai `Gal.putImageBytes`).
String shareImageName(Prediction p, {DateTime? waktu}) {
  final nama = shareFileName(p, waktu: waktu);
  return nama.endsWith('.png') ? nama.substring(0, nama.length - 4) : nama;
}

String _duaDigit(int nilai) => nilai.toString().padLeft(2, '0');

/// Ubah teks bebas menjadi potongan aman untuk nama berkas.
String _slug(String teks) {
  final slug = teks
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  if (slug.isEmpty) return 'properti';
  if (slug.length <= 40) return slug;
  return slug.substring(0, 40).replaceAll(RegExp(r'-+$'), '');
}

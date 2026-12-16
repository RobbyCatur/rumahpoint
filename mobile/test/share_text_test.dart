import 'package:flutter_test/flutter_test.dart';

import 'package:rumahpoint/features/prediction/domain/entities/prediction.dart';
import 'package:rumahpoint/features/prediction/domain/share_text.dart';

Prediction _prediction({
  String lokasi = 'Jakarta Selatan',
  String provinsi = 'DKI Jakarta',
  String kategori = 'Mahal',
  String rentangBawah = 'Rp 1,14 Miliar',
  String rentangAtas = 'Rp 1,90 Miliar',
  DateTime? createdAt,
}) {
  return Prediction(
    luasM2: 120,
    luasBangunan: 98,
    jumlahKamar: 3,
    jumlahKamarMandi: 2,
    usiaBangunan: 10,
    kondisi: 'Bekas',
    lokasi: lokasi,
    provinsi: provinsi,
    lokasiDidukung: true,
    estimasiHarga: 1520000000,
    estimasiString: 'Rp 1,52 Miliar',
    rentangBawah: rentangBawah,
    rentangAtas: rentangAtas,
    kategori: kategori,
    confidence: 0.952,
    createdAt: createdAt ?? DateTime(2025, 9, 12, 10, 45),
  );
}

void main() {
  group('predictionLocationLabel', () {
    test('menggabungkan lokasi dan provinsi', () {
      expect(
        predictionLocationLabel(_prediction()),
        'Jakarta Selatan, DKI Jakarta',
      );
    });

    test('hanya lokasi bila provinsi kosong', () {
      expect(
        predictionLocationLabel(_prediction(provinsi: '')),
        'Jakarta Selatan',
      );
    });
  });

  group('shareCaption', () {
    test('memuat harga, rentang, kategori, dan keyakinan', () {
      final teks = shareCaption(_prediction());

      expect(
        teks,
        contains('Estimasi RumahPoint: Jakarta Selatan, DKI Jakarta'),
      );
      expect(teks, contains('Perkiraan harga: Rp 1.520.000.000'));
      expect(
        teks,
        contains('Rentang ±25%: Rp 1,14 Miliar sampai Rp 1,90 Miliar'),
      );
      expect(teks, contains('Kategori: Mahal (keyakinan model 95,2%)'));
      expect(teks, contains('Luas tanah 120 m² · Bangunan 98 m²'));
      expect(teks, contains('3 kamar tidur · 2 kamar mandi'));
      expect(teks, isNot(contains('Bekas')));
      expect(teks, contains('bukan penilaian resmi'));
      expect(teks, contains('rumahpoint.soraven.web.id'));
    });

    test('tidak mencantumkan baris rentang bila datanya kosong', () {
      final teks = shareCaption(_prediction(rentangBawah: '', rentangAtas: ''));

      expect(teks, isNot(contains('Rentang')));
      expect(teks, contains('Perkiraan harga: Rp 1.520.000.000'));
    });

    test('subjek menyebut lokasi', () {
      expect(
        shareSubject(_prediction()),
        'Estimasi harga properti Jakarta Selatan, DKI Jakarta',
      );
    });
  });

  group('shareFileName', () {
    test('memakai tanggal prediksi dan slug lokasi', () {
      expect(
        shareFileName(_prediction()),
        'rumahpoint-jakarta-selatan-dki-jakarta-20250912-1045.png',
      );
    });

    test('waktu bisa diganti agar nama unik saat membagikan hasil lama', () {
      expect(
        shareFileName(_prediction(), waktu: DateTime(2026, 1, 2, 3, 4)),
        endsWith('-20260102-0304.png'),
      );
    });

    test('membersihkan karakter yang tidak aman untuk nama berkas', () {
      final nama = shareFileName(
        _prediction(lokasi: 'Kota "X"/Y', provinsi: 'Jawa/Timur'),
      );

      expect(nama, startsWith('rumahpoint-kota-x-y-jawa-timur-'));
      expect(nama, isNot(contains('/')));
      expect(nama, isNot(contains('"')));
    });

    test('memotong slug panjang dan tetap berakhiran .png', () {
      final nama = shareFileName(
        _prediction(
          lokasi: 'Kabupaten Dengan Nama Yang Sangat Panjang Sekali',
          provinsi: 'Provinsi Juga Panjang',
        ),
      );

      expect(nama, endsWith('.png'));
      // Slug dibatasi 40 karakter: 11 ("rumahpoint-") + 40 + 1 + 13 + 4.
      expect(nama.length, lessThanOrEqualTo(69));
    });

    test('nama gambar untuk galeri tanpa ekstensi', () {
      final nama = shareImageName(_prediction());

      expect(nama, 'rumahpoint-jakarta-selatan-dki-jakarta-20250912-1045');
      expect(nama, isNot(endsWith('.png')));
    });
  });
}

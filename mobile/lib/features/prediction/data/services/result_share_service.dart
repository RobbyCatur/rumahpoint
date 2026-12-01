import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:gal/gal.dart';
import 'package:share_plus/share_plus.dart';

import '../../domain/entities/prediction.dart';
import '../../domain/share_text.dart';

/// Hasil satu aksi bagikan/simpan yang perlu dilaporkan ke pengguna.
enum HasilBagikan {
  /// Share sheet tampil dan pengguna memilih tujuan.
  dibagikan,

  /// Pengguna menutup share sheet tanpa memilih apa pun.
  dibatalkan,

  /// Gambar tersimpan di galeri.
  disimpan,

  /// Tidak ada kanal share (mis. web tanpa Web Share API) → diunduh.
  diunduh,
}

/// Kegagalan bagikan/simpan dengan pesan yang aman ditampilkan.
class ShareException implements Exception {
  const ShareException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Menangkap kartu hasil prediksi menjadi PNG, lalu membagikannya lewat
/// share sheet sistem atau menyimpannya ke galeri.
///
/// Satu-satunya lapisan yang menyentuh plugin (`share_plus`, `gal`); UI hanya
/// memanggil metode di sini agar mudah diganti tiruan saat test.
class ResultShareService {
  const ResultShareService({this.pixelRatio = 3});

  /// Skala tangkapan: 360 × 3 = 1080 px, konsisten di semua perangkat.
  final double pixelRatio;

  /// Render [kunci] (sebuah `RepaintBoundary`) menjadi byte PNG.
  Future<Uint8List> tangkapGambar(GlobalKey kunci) async {
    final konteks = kunci.currentContext;
    final render = konteks?.findRenderObject();
    if (render is! RenderRepaintBoundary) {
      throw const ShareException('Kartu hasil belum siap. Coba lagi.');
    }
    if (render.debugNeedsPaint) {
      await WidgetsBinding.instance.endOfFrame;
    }

    final gambar = await render.toImage(pixelRatio: pixelRatio);
    try {
      final data = await gambar.toByteData(format: ui.ImageByteFormat.png);
      if (data == null) {
        throw const ShareException('Gambar hasil gagal dibuat. Coba lagi.');
      }
      return data.buffer.asUint8List();
    } finally {
      gambar.dispose();
    }
  }

  /// Buka share sheet sistem (WhatsApp, email, dll) dengan gambar + caption.
  Future<HasilBagikan> bagikan(
    Uint8List bytes,
    Prediction prediction, {
    Rect? sharePositionOrigin,
  }) async {
    final nama = shareFileName(prediction);
    final ShareResult hasil;
    try {
      hasil = await SharePlus.instance.share(
        ShareParams(
          files: [
            XFile.fromData(bytes, mimeType: 'image/png', name: nama),
          ],
          // `name` XFile diabaikan di Android/iOS, jadi nama berkas
          // ditetapkan lewat override.
          fileNameOverrides: [nama],
          text: shareCaption(prediction),
          subject: shareSubject(prediction),
          sharePositionOrigin: sharePositionOrigin,
        ),
      );
    } on Exception catch (e) {
      throw ShareException('Tidak ada aplikasi untuk membagikan gambar. ($e)');
    }

    return switch (hasil.status) {
      ShareResultStatus.dismissed => HasilBagikan.dibatalkan,
      ShareResultStatus.unavailable => HasilBagikan.diunduh,
      _ => HasilBagikan.dibagikan,
    };
  }

  /// Simpan gambar ke galeri perangkat.
  Future<HasilBagikan> simpanKeGaleri(
    Uint8List bytes,
    Prediction prediction,
  ) async {
    if (kIsWeb) {
      throw const ShareException(
        'Galeri hanya tersedia di aplikasi. Di web, gunakan Bagikan lalu '
        'unduh gambarnya.',
      );
    }

    try {
      // `putImageBytes` meminta izin sendiri saat dibutuhkan.
      await Gal.putImageBytes(bytes, name: shareImageName(prediction));
    } on GalException catch (e) {
      throw ShareException(switch (e.type) {
        GalExceptionType.permissionDenied =>
          'Izin galeri ditolak. Aktifkan izin penyimpanan di Pengaturan.',
        GalExceptionType.notEnoughSpace => 'Ruang penyimpanan tidak cukup.',
        GalExceptionType.notSupportedFormat =>
          'Format gambar tidak didukung galeri perangkat ini.',
        GalExceptionType.unexpected =>
          'Gambar gagal disimpan ke galeri. Coba lagi.',
      });
    }

    return HasilBagikan.disimpan;
  }
}

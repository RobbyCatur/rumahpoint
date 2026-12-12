import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../theme.dart';
import '../../data/services/result_share_service.dart';
import '../../domain/entities/prediction.dart';
import '../providers/share_providers.dart';
import 'share_result_card.dart';

/// Aksi yang dipilih pengguna di pratinjau bagikan.
enum AksiBagikan { bagikan, simpan }

/// Hasil pratinjau: aksi pilihan + gambar PNG yang sudah ditangkap.
typedef PermintaanBagikan = ({AksiBagikan aksi, Uint8List bytes});

/// Buka pratinjau kartu hasil lalu jalankan aksi bagikan/simpan.
///
/// Dipakai layar Hasil maupun kartu Riwayat supaya perilakunya sama.
Future<void> bagikanHasilPrediksi({
  required BuildContext context,
  required WidgetRef ref,
  required Prediction prediction,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final service = ref.read(resultShareServiceProvider);

  final permintaan = await showShareResultSheet(context, prediction);
  if (permintaan == null) return;

  try {
    final hasil = switch (permintaan.aksi) {
      AksiBagikan.bagikan => await service.bagikan(
        permintaan.bytes,
        prediction,
      ),
      AksiBagikan.simpan => await service.simpanKeGaleri(
        permintaan.bytes,
        prediction,
      ),
    };

    final pesan = switch (hasil) {
      HasilBagikan.disimpan => 'Gambar disimpan ke galeri.',
      HasilBagikan.diunduh => 'Gambar diunduh.',
      HasilBagikan.dibagikan || HasilBagikan.dibatalkan => null,
    };
    if (pesan != null) {
      messenger.showSnackBar(SnackBar(content: Text(pesan)));
    }
  } on ShareException catch (e) {
    messenger.showSnackBar(SnackBar(content: Text(e.message)));
  }
}

/// Tampilkan pratinjau kartu (persis gambar yang dibagikan) di bottom sheet.
///
/// Mengembalikan `null` bila pengguna menutup sheet tanpa memilih aksi.
Future<PermintaanBagikan?> showShareResultSheet(
  BuildContext context,
  Prediction prediction,
) {
  return showModalBottomSheet<PermintaanBagikan>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    backgroundColor: Colors.transparent,
    constraints: BoxConstraints(
      maxHeight: MediaQuery.sizeOf(context).height * 0.92,
    ),
    builder: (_) => _ShareResultSheet(prediction: prediction),
  );
}

class _ShareResultSheet extends ConsumerStatefulWidget {
  const _ShareResultSheet({required this.prediction});

  final Prediction prediction;

  @override
  ConsumerState<_ShareResultSheet> createState() => _ShareResultSheetState();
}

class _ShareResultSheetState extends ConsumerState<_ShareResultSheet> {
  final _kunci = GlobalKey();
  bool _sibuk = false;
  String? _galat;

  Future<void> _pilih(AksiBagikan aksi) async {
    if (_sibuk) return;
    setState(() {
      _sibuk = true;
      _galat = null;
    });

    try {
      // Logo harus selesai dimuat sebelum kartu ditangkap, kalau tidak
      // gambarnya kosong.
      try {
        await precacheImage(const AssetImage('assets/rumahpoint.png'), context);
      } catch (_) {
        // Logo gagal dimuat bukan alasan membatalkan; kartu tetap berguna.
      }
      await WidgetsBinding.instance.endOfFrame;

      final bytes = await ref
          .read(resultShareServiceProvider)
          .tangkapGambar(_kunci);
      if (!mounted) return;
      Navigator.of(context).pop((aksi: aksi, bytes: bytes));
    } on ShareException catch (e) {
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _galat = e.message;
      });
    } on Exception {
      if (!mounted) return;
      setState(() {
        _sibuk = false;
        _galat = 'Gambar hasil gagal dibuat. Coba lagi.';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final lebarTersedia = MediaQuery.sizeOf(context).width - 40;
    final skala = lebarTersedia < ShareResultCard.lebar
        ? lebarTersedia / ShareResultCard.lebar
        : 1.0;

    return Container(
      decoration: BoxDecoration(
        color: tone.surface,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: tone.border,
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 10, 12, 0),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Bagikan hasil',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: tone.text,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Pratinjau gambar yang akan dibagikan.',
                        style: TextStyle(fontSize: 12, color: tone.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: _sibuk ? null : () => Navigator.of(context).pop(),
                  tooltip: 'Tutup',
                  icon: Icon(Icons.close_rounded, color: tone.textMuted),
                ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Center(
                child: SizedBox(
                  width: ShareResultCard.lebar * skala,
                  height: ShareResultCard.tinggi * skala,
                  child: FittedBox(
                    fit: BoxFit.contain,
                    child: RepaintBoundary(
                      key: _kunci,
                      child: ShareResultCard(prediction: widget.prediction),
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
              child: Column(
                children: [
                  if (_galat != null) ...[
                    Text(
                      _galat!,
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 12, color: tone.error),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_sibuk) ...[
                    Text(
                      'Menyiapkan gambar…',
                      style: TextStyle(fontSize: 12, color: tone.textMuted),
                    ),
                    const SizedBox(height: 10),
                  ],
                  Row(
                    children: [
                      if (!kIsWeb) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: _sibuk
                                ? null
                                : () => _pilih(AksiBagikan.simpan),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            label: const Text('Simpan galeri'),
                            style: OutlinedButton.styleFrom(
                              minimumSize: const Size.fromHeight(54),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: _sibuk
                              ? null
                              : () => _pilih(AksiBagikan.bagikan),
                          icon: const Icon(Icons.share_rounded, size: 18),
                          label: Text(kIsWeb ? 'Unduh gambar' : 'Bagikan'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

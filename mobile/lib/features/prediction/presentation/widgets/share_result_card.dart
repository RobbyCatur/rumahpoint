import 'package:flutter/material.dart';

import '../../../../core/format.dart';
import '../../../../theme.dart';
import '../../domain/entities/prediction.dart';
import '../../domain/share_text.dart';

/// Kartu hasil prediksi yang dibagikan sebagai gambar (PNG).
///
/// Sengaja **selalu tema terang** dan berukuran tetap: hasil tangkapan layar
/// harus sama di semua perangkat, tidak ikut mode gelap maupun ukuran huruf
/// sistem. Ukuran tetap juga membuat penskalaan pratinjau di layar sempit
/// dapat dihitung pasti (`FittedBox`).
class ShareResultCard extends StatelessWidget {
  const ShareResultCard({super.key, required this.prediction});

  final Prediction prediction;

  /// Lebar & tinggi logis kartu. Ditangkap pada `pixelRatio: 3` → 1080 px.
  static const lebar = 360.0;
  static const tinggi = 580.0;

  /// Rasio tinggi/lebar, dipakai pratinjau untuk menghitung ruang.
  static const rasio = tinggi / lebar;

  @override
  Widget build(BuildContext context) {
    final p = prediction;

    return SizedBox(
      width: lebar,
      height: tinggi,
      child: MediaQuery(
        data: const MediaQueryData(
          size: Size(lebar, tinggi),
          devicePixelRatio: 3,
          textScaler: TextScaler.noScaling,
        ),
        child: Material(
          color: Colors.white,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 20, 22, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const _Header(),
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.line),
                const SizedBox(height: 14),
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'PERKIRAAN HARGA',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.7,
                          color: AppColors.amberDark,
                        ),
                      ),
                    ),
                    _KategoriChip(kategori: p.kategori),
                  ],
                ),
                const SizedBox(height: 8),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    formatRupiah(p.estimasiHarga),
                    style: const TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w800,
                      color: AppColors.ink,
                      height: 1.15,
                    ),
                  ),
                ),
                if (p.rentangBawah.isNotEmpty && p.rentangAtas.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(
                    'Rentang ±25%: ${p.rentangBawah} sampai ${p.rentangAtas}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppColors.muted,
                    ),
                  ),
                ],
                const SizedBox(height: 14),
                _DetailRow(
                  label: 'Luas tanah',
                  value: '${formatLuas(p.luasM2)} m²',
                ),
                _DetailRow(
                  label: 'Luas bangunan',
                  value: '${formatLuas(p.luasBangunan)} m²',
                ),
                _DetailRow(label: 'Kamar tidur', value: '${p.jumlahKamar}'),
                _DetailRow(
                  label: 'Kamar mandi',
                  value: '${p.jumlahKamarMandi}',
                ),
                _DetailRow(label: 'Kondisi', value: p.kondisi),
                _DetailRow(
                  label: 'Lokasi',
                  value: predictionLocationLabel(p),
                  isLast: true,
                ),
                if (!p.lokasiDidukung) ...[
                  const SizedBox(height: 10),
                  const _WarningNote(),
                ],
                const Spacer(),
                Text(
                  'Rentang ±25% hanya perkiraan kasar, bukan jaminan harga.',
                  style: TextStyle(
                    fontSize: 9.5,
                    height: 1.3,
                    color: AppColors.muted.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Perkiraan data historis, bukan penilaian resmi.',
                  style: TextStyle(
                    fontSize: 10,
                    height: 1.35,
                    color: AppColors.muted.withValues(alpha: 0.9),
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    Text(
                      formatTanggal(p.createdAt),
                      style: const TextStyle(
                        fontSize: 10,
                        color: AppColors.muted,
                      ),
                    ),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'rumahpoint.soraven.web.id',
                        textAlign: TextAlign.end,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: AppColors.amberDark,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(12),
          child: Image.asset(
            'assets/rumahpoint.png',
            width: 40,
            height: 40,
            fit: BoxFit.cover,
            filterQuality: FilterQuality.high,
          ),
        ),
        const SizedBox(width: 10),
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'RumahPoint',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                  color: AppColors.ink,
                  height: 1.2,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Estimasi Harga Properti',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 10.5, color: AppColors.muted),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({
    required this.label,
    required this.value,
    this.isLast = false,
  });

  final String label;
  final String value;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 11),
      decoration: BoxDecoration(
        border: isLast
            ? null
            : const Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(fontSize: 11.5, color: AppColors.muted),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: AppColors.ink,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _KategoriChip extends StatelessWidget {
  const _KategoriChip({required this.kategori});

  final String kategori;

  @override
  Widget build(BuildContext context) {
    final isMurah = kategori.toLowerCase() == 'murah';
    final fg = isMurah ? AppColors.success : AppColors.danger;
    final bg = isMurah ? AppColors.successSoft : AppColors.dangerSoft;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isMurah ? Icons.trending_down_rounded : Icons.trending_up_rounded,
            size: 12,
            color: fg,
          ),
          const SizedBox(width: 4),
          Text(
            kategori,
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

class _WarningNote extends StatelessWidget {
  const _WarningNote();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.amberSoft,
        borderRadius: BorderRadius.circular(8),
      ),
      child: const Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.info_outline_rounded,
            size: 13,
            color: AppColors.amberDark,
          ),
          SizedBox(width: 6),
          Expanded(
            child: Text(
              'Data historis wilayah ini masih terbatas, jadi perkiraan bisa '
              'kurang akurat.',
              style: TextStyle(
                fontSize: 10,
                height: 1.35,
                color: AppColors.amberDark,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

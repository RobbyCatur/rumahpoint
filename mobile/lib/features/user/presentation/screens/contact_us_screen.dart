import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../theme.dart';
import '../../../../screens/report_issue_screen.dart';

class ContactUsScreen extends StatelessWidget {
  const ContactUsScreen({super.key});

  static const _webUrl = 'https://rumahpoint.soraven.web.id';

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang dan kontak')),
      body: AppPage(
        children: [
          const SizedBox(height: 4),
          Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: tone.tintBg,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: tone.tintBorder),
                ),
                child: Icon(
                  Icons.groups_outlined,
                  color: tone.tintText,
                  size: 26,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Proyek PBL mahasiswa',
                      style: Theme.of(
                        context,
                      ).textTheme.titleMedium?.copyWith(color: tone.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Teknologi Informasi, Politeknik Negeri Malang',
                      style: TextStyle(fontSize: 12.5, color: tone.textMuted),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const AppNote(
            message:
                'RumahPoint dikembangkan sebagai proyek pembelajaran, '
                'bukan layanan komersial. Belum ada tim dukungan penuh waktu '
                'di luar kanal proyek.',
            tone: AppNoteTone.info,
          ),
          const SizedBox(height: 22),
          AppMenuGroup(
            title: 'Kanal resmi',
            children: [
              AppMenuRow(
                icon: Icons.language_rounded,
                label: 'Situs web proyek',
                description: _webUrl,
                onTap: () => _salin(context),
              ),
              const AppMenuRow(
                icon: Icons.school_outlined,
                label: 'Kampus',
                description:
                    'Politeknik Negeri Malang, Jl. Soekarno Hatta '
                    'No. 9, Lowokwaru, Kota Malang',
              ),
            ],
          ),
          const SizedBox(height: 22),
          Text(
            'Melaporkan masalah & menghubungi pengelola',
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: tone.text),
          ),
          const SizedBox(height: 6),
          Text(
            'Kunjungi situs web RumahPoint untuk melihat informasi proyek '
            'dan dokumentasi. Untuk melaporkan kendala, bertanya soal '
            'ketentuan, atau mengajukan permintaan terkait akun dan '
            'penghapusan data, susun draf laporan lewat tombol di bawah '
            '(sertakan langkah kejadian, versi aplikasi, dan jenis perangkat).',
            style: TextStyle(fontSize: 13, height: 1.6, color: tone.textMuted),
          ),
          const SizedBox(height: 14),
          AppButton(
            label: 'Siapkan laporan masalah',
            icon: Icons.bug_report_outlined,
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute(builder: (_) => const ReportIssueScreen()),
            ),
          ),
          const SizedBox(height: 10),
          AppButton(
            label: 'Salin alamat web',
            icon: Icons.copy_rounded,
            variant: AppButtonVariant.outline,
            onPressed: () => _salin(context),
          ),
        ],
      ),
    );
  }

  Future<void> _salin(BuildContext context) async {
    await Clipboard.setData(const ClipboardData(text: _webUrl));
    if (context.mounted) {
      showAppSnackBar(context, 'Alamat web disalin.');
    }
  }
}

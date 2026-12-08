import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/ui/app_widgets.dart';

class ReportIssueScreen extends StatefulWidget {
  const ReportIssueScreen({super.key});

  @override
  State<ReportIssueScreen> createState() => _ReportIssueScreenState();
}

class _ReportIssueScreenState extends State<ReportIssueScreen> {
  final _formKey = GlobalKey<FormState>();
  final _descController = TextEditingController();

  static const _issuesUrl = 'https://github.com/RobbyCatur/rumahpoint/issues';
  static const _categories = [
    'Hasil prediksi tidak masuk akal',
    'Aplikasi tiba-tiba berhenti',
    'Halaman tidak bisa dimuat',
    'Tombol tidak berfungsi',
    'Masalah masuk atau keluar akun',
    'Lainnya',
  ];

  String? _selectedCategory;

  @override
  void dispose() {
    _descController.dispose();
    super.dispose();
  }

  Future<void> _salinLaporan() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final laporan =
        'Kategori\n$_selectedCategory\n\n'
        'Deskripsi\n${_descController.text.trim()}\n\n'
        'Aplikasi RumahPoint 1.0.0';
    await _salin(
      laporan,
      'Laporan disalin. Tempel pada issue baru di repositori proyek.',
    );
  }

  Future<void> _salin(String value, String message) async {
    try {
      await Clipboard.setData(ClipboardData(text: value));
      if (mounted) showAppSnackBar(context, message);
    } catch (_) {
      if (mounted) {
        showAppSnackBar(
          context,
          'Belum berhasil menyalin. Coba lagi.',
          danger: true,
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Laporkan masalah')),
      body: Form(
        key: _formKey,
        child: AppPage(
          children: [
            const AppNote(
              message:
                  'Isi detail masalah, lalu salin laporan dan tempel pada '
                  'issue baru di repositori proyek. Sertakan jenis perangkat '
                  'dan langkah untuk mengulangi masalahnya.',
              tone: AppNoteTone.info,
            ),
            const SizedBox(height: 24),
            DropdownButtonFormField<String>(
              initialValue: _selectedCategory,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Kategori masalah'),
              hint: const Text('Pilih kategori'),
              items: _categories
                  .map(
                    (category) => DropdownMenuItem(
                      value: category,
                      child: Text(category),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _selectedCategory = value),
              validator: (value) => value == null
                  ? 'Pilih kategori masalah terlebih dahulu.'
                  : null,
            ),
            const SizedBox(height: 20),
            TextFormField(
              controller: _descController,
              minLines: 5,
              maxLines: 10,
              maxLength: 500,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Deskripsi masalah',
                alignLabelWithHint: true,
                hintText:
                    'Jelaskan langkah yang dilakukan, hasil yang '
                    'diharapkan, dan pesan galat yang muncul.',
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return 'Deskripsi masalah wajib diisi.';
                }
                if (value.trim().length < 20) {
                  return 'Jelaskan masalah dengan minimal 20 karakter.';
                }
                return null;
              },
            ),
            const SizedBox(height: 20),
            AppButton(
              label: 'Salin laporan',
              icon: Icons.copy_rounded,
              onPressed: _salinLaporan,
            ),
            const SizedBox(height: 24),
            const SelectableText(_issuesUrl),
            const SizedBox(height: 12),
            AppButton(
              label: 'Salin alamat pelaporan',
              icon: Icons.link_rounded,
              variant: AppButtonVariant.outline,
              onPressed: () => _salin(_issuesUrl, 'Alamat pelaporan disalin.'),
            ),
          ],
        ),
      ),
    );
  }
}

import 'package:flutter/material.dart';

import '../../../../core/ui/app_widgets.dart';
import '../../../../screens/disclaimer_screen.dart';
import '../../../../screens/faq_screen.dart';
import '../../../../screens/privacy_screen.dart';
import '../../../../screens/terms_screen.dart';
import '../../../../theme.dart';
import 'contact_us_screen.dart';

class HelpRegulationScreen extends StatelessWidget {
  const HelpRegulationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan dan ketentuan')),
      body: AppPage(
        children: [
          const SizedBox(height: 4),
          AppMenuGroup(
            title: 'Bantuan',
            children: [
              AppMenuRow(
                icon: Icons.quiz_outlined,
                label: 'Pertanyaan umum',
                description: 'Cara kerja prediksi, data, dan akun',
                onTap: () => _buka(context, const FaqScreen()),
              ),
              AppMenuRow(
                icon: Icons.support_agent_rounded,
                label: 'Tentang dan kontak',
                description: 'Pengelola proyek dan saluran resmi',
                onTap: () => _buka(context, const ContactUsScreen()),
              ),
            ],
          ),
          const SizedBox(height: 22),
          AppMenuGroup(
            title: 'Ketentuan',
            children: [
              AppMenuRow(
                icon: Icons.description_outlined,
                label: 'Syarat dan ketentuan',
                onTap: () => _buka(context, const TermsScreen()),
              ),
              AppMenuRow(
                icon: Icons.privacy_tip_outlined,
                label: 'Kebijakan privasi',
                onTap: () => _buka(context, const PrivacyScreen()),
              ),
              AppMenuRow(
                icon: Icons.gavel_outlined,
                label: 'Disclaimer estimasi',
                description: 'Batas penggunaan hasil prediksi',
                onTap: () => _buka(context, const DisclaimerScreen()),
              ),
            ],
          ),
          const SizedBox(height: 32),
          Center(
            child: Column(
              children: [
                Text(
                  'RumahPoint 1.0.0',
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: tone.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'PBL Teknologi Informasi, Politeknik Negeri Malang',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 11.5, color: tone.textMuted),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _buka(BuildContext context, Widget screen) {
    Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (_) => screen),
    );
  }
}

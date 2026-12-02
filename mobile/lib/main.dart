import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/api_config.dart';
import 'features/prediction/presentation/providers/prediction_providers.dart';
import 'providers/theme_provider.dart';
import 'router.dart';
import 'theme.dart';

void main() {
  // Cetak sekali alamat backend yang dipakai build ini. Salah alamat adalah
  // penyebab tersering "Tidak bisa menghubungi server" saat dev (emulator
  // butuh 10.0.2.2, bukan 127.0.0.1).
  if (kDebugMode) {
    debugPrint('[RumahPoint] ${alamatBackendRingkas()}');
  }
  runApp(const ProviderScope(child: RumahPointApp()));
}

class RumahPointApp extends ConsumerStatefulWidget {
  const RumahPointApp({super.key});

  @override
  ConsumerState<RumahPointApp> createState() => _RumahPointAppState();
}

class _RumahPointAppState extends ConsumerState<RumahPointApp> {
  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(predictionControllerProvider.notifier).loadHistory(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final themeMode = ref.watch(themeModeProvider);
    final router = ref.watch(routerProvider);

    return MaterialApp.router(
      title: 'RumahPoint',
      debugShowCheckedModeBanner: false,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: buildAppTheme(),
      darkTheme: buildDarkTheme(),
      themeMode: themeMode,
      routerConfig: router,
    );
  }
}

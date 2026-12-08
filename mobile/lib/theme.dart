import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Palet tetap untuk permukaan yang selalu terang (mis. kartu bagikan hasil).
/// Layar biasa wajib memakai [AppTone.of] agar mode gelap ikut benar.
class AppColors {
  AppColors._();

  static const amber = Color(0xFFD97706);
  static const amberDark = Color(0xFFB45309);
  static const amberSoft = Color(0xFFFBF0DA);

  static const ink = Color(0xFF1A2420);
  static const muted = Color(0xFF5C6B63);

  static const link = Color(0xFF2B5F8F);
  static const line = Color(0xFFE3DCCF);
  static const background = Color(0xFFF4F0E7);
  static const surface = Color(0xFFFFFDF8);

  static const success = Color(0xFF2F6B4B);
  static const successSoft = Color(0xFFE7F1EA);
  static const danger = Color(0xFFA53A2C);
  static const dangerSoft = Color(0xFFF9E9E4);
}

/// Token warna untuk satu mode tampilan. Nama sengaja semantik, bukan nama
/// warna, supaya layar tidak perlu tahu hex dan mode gelap tidak dijangkau
/// dengan `Colors.white` / `Colors.black87` yang tersebar.
class AppTone {
  const AppTone({
    required this.isDark,
    required this.text,
    required this.textSoft,
    required this.textMuted,
    required this.surface,
    required this.surfaceAlt,
    required this.scaffold,
    required this.border,
    required this.borderStrong,
    required this.tintBg,
    required this.tintBorder,
    required this.tintText,
    required this.primary,
    required this.onPrimary,
    required this.accent,
    required this.onAccent,
    required this.link,
    required this.error,
    required this.positive,
    required this.positiveBg,
    required this.negative,
    required this.negativeBg,
    required this.shadow,
  });

  final bool isDark;

  /// Judul dan teks utama.
  final Color text;

  /// Paragraf isi.
  final Color textSoft;

  /// Label, keterangan kecil, ikon pendamping.
  final Color textMuted;

  /// Latar kartu dan bidang input.
  final Color surface;

  /// Bidang cekung di dalam kartu, mis. ringkasan atau kolom input.
  final Color surfaceAlt;

  /// Latar halaman.
  final Color scaffold;

  /// Garis pemisah dan tepi bidang.
  final Color border;

  /// Tepi yang perlu sedikit lebih tegas (tombol outline, fokus).
  final Color borderStrong;

  /// Latar catatan (mis. peringatan cakupan data).
  final Color tintBg;

  final Color tintBorder;

  /// Teks di atas [tintBg].
  final Color tintText;

  /// Warna tombol utama dan penanda terpilih.
  final Color primary;

  final Color onPrimary;

  /// Aksen amber untuk label, grafik, dan sorotan.
  final Color accent;

  final Color onAccent;

  /// Tautan/aksi sekunder.
  final Color link;

  final Color error;
  final Color positive;
  final Color positiveBg;
  final Color negative;
  final Color negativeBg;

  /// Bayangan tipis untuk satu atau dua elemen yang memang perlu terangkat.
  final Color shadow;

  static const light = AppTone(
    isDark: false,
    text: Color(0xFF1A2420),
    textSoft: Color(0xFF34423B),
    textMuted: Color(0xFF5C6B63),
    surface: Color(0xFFFFFDF8),
    surfaceAlt: Color(0xFFF8F4EB),
    scaffold: Color(0xFFF4F0E7),
    border: Color(0xFFE3DCCF),
    borderStrong: Color(0xFFCBBFA9),
    tintBg: Color(0xFFFBF1DD),
    tintBorder: Color(0xFFE8D3A9),
    tintText: Color(0xFF7A4A0D),
    primary: Color(0xFF1F3D2F),
    onPrimary: Color(0xFFFBF7EC),
    accent: Color(0xFFB45309),
    onAccent: Color(0xFFFFF9EF),
    link: Color(0xFF2B5F8F),
    error: Color(0xFFA53A2C),
    positive: Color(0xFF2F6B4B),
    positiveBg: Color(0xFFE7F1EA),
    negative: Color(0xFFA53A2C),
    negativeBg: Color(0xFFF9E9E4),
    shadow: Color(0x1A0E1A14),
  );

  static const dark = AppTone(
    isDark: true,
    text: Color(0xFFF4F0E6),
    textSoft: Color(0xFFD8D3C8),
    textMuted: Color(0xFFA7B0A9),
    surface: Color(0xFF161D19),
    surfaceAlt: Color(0xFF1C241F),
    scaffold: Color(0xFF0C110E),
    border: Color(0xFF2B3630),
    borderStrong: Color(0xFF415048),
    tintBg: Color(0xFF2A2112),
    tintBorder: Color(0xFF49371C),
    tintText: Color(0xFFF2D39C),
    primary: Color(0xFFE8B76A),
    onPrimary: Color(0xFF261B09),
    accent: Color(0xFFF0B868),
    onAccent: Color(0xFF241A09),
    link: Color(0xFF9DC2EC),
    error: Color(0xFFF2A89B),
    positive: Color(0xFF83D6A9),
    positiveBg: Color(0xFF123326),
    negative: Color(0xFFF2A89B),
    negativeBg: Color(0xFF3B1813),
    shadow: Color(0x66000000),
  );

  static AppTone of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? dark : light;
}

/// Radius dipakai berulang agar bahasa bentuk konsisten: bidang 14, kartu 16,
/// lembar 20, pil penuh.
class AppRadius {
  AppRadius._();

  static const field = 12.0;
  static const card = 16.0;
  static const sheet = 20.0;
}

/// Jarak laidar. Layar memakai kelipatan ini agar ritme tidak acak.
class AppSpace {
  AppSpace._();

  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 12.0;
  static const lg = 16.0;
  static const xl = 24.0;
  static const xxl = 32.0;
}

ThemeData buildAppTheme() => _build(Brightness.light);
ThemeData buildDarkTheme() => _build(Brightness.dark);

ThemeData _build(Brightness brightness) {
  final tone = brightness == Brightness.dark ? AppTone.dark : AppTone.light;
  final scheme = ColorScheme.fromSeed(
    seedColor: AppColors.amber,
    brightness: brightness,
  ).copyWith(
    primary: tone.primary,
    onPrimary: tone.onPrimary,
    secondary: tone.accent,
    onSecondary: tone.onAccent,
    surface: tone.surface,
    onSurface: tone.text,
    surfaceContainerLowest: tone.scaffold,
    surfaceContainerLow: tone.surfaceAlt,
    surfaceContainer: tone.surfaceAlt,
    surfaceContainerHigh: tone.surface,
    surfaceContainerHighest: tone.surfaceAlt,
    outline: tone.border,
    outlineVariant: tone.border,
    error: tone.error,
    onError: tone.onPrimary,
  );

  final baseText = brightness == Brightness.dark
      ? Typography.material2021().white
      : Typography.material2021().black;
  final textTheme = baseText
      .copyWith(
        displaySmall: baseText.displaySmall?.copyWith(
          fontSize: 32,
          height: 1.16,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.8,
        ),
        headlineMedium: baseText.headlineMedium?.copyWith(
          fontSize: 26,
          height: 1.2,
          fontWeight: FontWeight.w800,
          letterSpacing: -0.5,
        ),
        headlineSmall: baseText.headlineSmall?.copyWith(
          fontSize: 22,
          height: 1.25,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.3,
        ),
        titleLarge: baseText.titleLarge?.copyWith(
          fontSize: 19,
          height: 1.3,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.2,
        ),
        titleMedium: baseText.titleMedium?.copyWith(
          fontSize: 16,
          height: 1.35,
          fontWeight: FontWeight.w600,
        ),
        titleSmall: baseText.titleSmall?.copyWith(
          fontSize: 14,
          height: 1.4,
          fontWeight: FontWeight.w600,
        ),
        bodyLarge: baseText.bodyLarge?.copyWith(fontSize: 16, height: 1.55),
        bodyMedium: baseText.bodyMedium?.copyWith(fontSize: 14, height: 1.55),
        bodySmall: baseText.bodySmall?.copyWith(fontSize: 13, height: 1.5),
        labelLarge: baseText.labelLarge?.copyWith(
          fontSize: 15,
          fontWeight: FontWeight.w700,
        ),
        labelMedium: baseText.labelMedium?.copyWith(
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
        labelSmall: baseText.labelSmall?.copyWith(
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      )
      .apply(bodyColor: tone.textSoft, displayColor: tone.text);

  final overlay = (brightness == Brightness.dark
          ? SystemUiOverlayStyle.light
          : SystemUiOverlayStyle.dark)
      .copyWith(
    statusBarColor: Colors.transparent,
    systemNavigationBarColor: tone.surface,
    systemNavigationBarIconBrightness:
        brightness == Brightness.dark ? Brightness.light : Brightness.dark,
  );

  final fieldBorder = OutlineInputBorder(
    borderRadius: BorderRadius.circular(AppRadius.field),
    borderSide: BorderSide(color: tone.border),
  );

  return ThemeData(
    useMaterial3: true,
    brightness: brightness,
    colorScheme: scheme,
    textTheme: textTheme,
    scaffoldBackgroundColor: tone.scaffold,
    splashFactory: InkSparkle.splashFactory,
    appBarTheme: AppBarTheme(
      backgroundColor: tone.scaffold,
      foregroundColor: tone.text,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      titleSpacing: AppSpace.lg,
      systemOverlayStyle: overlay,
      titleTextStyle: TextStyle(
        color: tone.text,
        fontSize: 17,
        height: 1.35,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      iconTheme: IconThemeData(color: tone.text, size: 22),
      actionsIconTheme: IconThemeData(color: tone.text, size: 22),
    ),
    cardTheme: CardThemeData(
      color: tone.surface,
      surfaceTintColor: Colors.transparent,
      shadowColor: Colors.transparent,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: tone.border),
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: tone.surface,
      hintStyle: TextStyle(color: tone.textMuted, fontSize: 14),
      labelStyle: TextStyle(color: tone.textMuted, fontSize: 13.5),
      floatingLabelStyle: TextStyle(
        color: tone.accent,
        fontSize: 13,
        fontWeight: FontWeight.w600,
      ),
      prefixIconColor: tone.textMuted,
      suffixIconColor: tone.textMuted,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
      border: fieldBorder,
      enabledBorder: fieldBorder,
      disabledBorder: fieldBorder,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: tone.accent, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: tone.error),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
        borderSide: BorderSide(color: tone.error, width: 1.5),
      ),
      errorStyle: TextStyle(color: tone.error, fontSize: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.disabled)
              ? tone.border
              : tone.primary,
        ),
        foregroundColor: WidgetStatePropertyAll(tone.onPrimary),
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(52)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ),
        textStyle: WidgetStatePropertyAll(
          textTheme.labelLarge?.copyWith(fontSize: 15),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
        ),
        elevation: const WidgetStatePropertyAll(0),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tone.text),
        minimumSize: const WidgetStatePropertyAll(Size.fromHeight(50)),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 18, vertical: 13),
        ),
        textStyle: WidgetStatePropertyAll(
          textTheme.labelLarge?.copyWith(fontSize: 14.5),
        ),
        side: WidgetStateProperty.resolveWith(
          (states) => BorderSide(
            color: states.contains(WidgetState.focused)
                ? tone.accent
                : tone.borderStrong,
            width: states.contains(WidgetState.focused) ? 1.5 : 1,
          ),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
          ),
        ),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tone.accent),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        textStyle: WidgetStatePropertyAll(
          textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    iconButtonTheme: IconButtonThemeData(
      style: ButtonStyle(
        foregroundColor: WidgetStatePropertyAll(tone.text),
        minimumSize: const WidgetStatePropertyAll(Size(44, 44)),
        iconSize: const WidgetStatePropertyAll(22),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: tone.surface,
      surfaceTintColor: Colors.transparent,
      indicatorColor: tone.tintBg,
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
      ),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 23,
          color: states.contains(WidgetState.selected)
              ? tone.tintText
              : tone.textMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11.5,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
          color: states.contains(WidgetState.selected)
              ? tone.text
              : tone.textMuted,
        ),
      ),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
    ),
    bottomSheetTheme: BottomSheetThemeData(
      backgroundColor: tone.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: tone.surface,
      modalBarrierColor: Colors.black.withValues(alpha: 0.45),
      elevation: 0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.sheet)),
      ),
      dragHandleColor: tone.borderStrong,
      dragHandleSize: const Size(36, 4),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: tone.surface,
      surfaceTintColor: Colors.transparent,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
        side: BorderSide(color: tone.border),
      ),
      titleTextStyle: textTheme.titleLarge?.copyWith(color: tone.text),
      contentTextStyle: textTheme.bodyMedium?.copyWith(color: tone.textSoft),
      insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: tone.text,
      contentTextStyle: TextStyle(color: tone.surface, fontSize: 13.5),
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
    ),
    dividerTheme: DividerThemeData(
      color: tone.border,
      thickness: 1,
      space: 1,
    ),
    listTileTheme: ListTileThemeData(
      iconColor: tone.textMuted,
      textColor: tone.text,
      titleTextStyle: textTheme.titleSmall?.copyWith(color: tone.text),
      subtitleTextStyle: textTheme.bodySmall?.copyWith(color: tone.textMuted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16),
      minVerticalPadding: 12,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.field),
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? tone.onPrimary
            : tone.surface,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? tone.primary
            : tone.borderStrong,
      ),
      trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
    ),
    checkboxTheme: CheckboxThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? tone.primary
            : Colors.transparent,
      ),
      checkColor: WidgetStatePropertyAll(tone.onPrimary),
      side: BorderSide(color: tone.borderStrong, width: 1.5),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
    ),
    radioTheme: RadioThemeData(
      fillColor: WidgetStateProperty.resolveWith(
        (states) => states.contains(WidgetState.selected)
            ? tone.primary
            : tone.borderStrong,
      ),
    ),
    sliderTheme: SliderThemeData(
      activeTrackColor: tone.accent,
      thumbColor: tone.accent,
      inactiveTrackColor: tone.border,
      overlayColor: tone.accent.withValues(alpha: 0.12),
      trackHeight: 4,
      thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 9),
      overlayShape: const RoundSliderOverlayShape(overlayRadius: 20),
    ),
    progressIndicatorTheme: ProgressIndicatorThemeData(
      color: tone.accent,
      linearTrackColor: tone.border,
      circularTrackColor: Colors.transparent,
    ),
    chipTheme: ChipThemeData(
      backgroundColor: tone.surface,
      selectedColor: tone.tintBg,
      side: BorderSide(color: tone.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      labelStyle: TextStyle(color: tone.text, fontSize: 12.5),
      secondaryLabelStyle: TextStyle(color: tone.tintText, fontSize: 12.5),
      showCheckmark: false,
    ),
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? tone.primary
              : Colors.transparent,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? tone.onPrimary
              : tone.textMuted,
        ),
        side: WidgetStatePropertyAll(BorderSide(color: tone.border)),
        textStyle: WidgetStatePropertyAll(
          textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
        minimumSize: const WidgetStatePropertyAll(Size(0, 44)),
      ),
    ),
    tooltipTheme: TooltipThemeData(
      decoration: BoxDecoration(
        color: tone.text,
        borderRadius: BorderRadius.circular(8),
      ),
      textStyle: TextStyle(color: tone.surface, fontSize: 12),
    ),
    expansionTileTheme: ExpansionTileThemeData(
      iconColor: tone.textMuted,
      collapsedIconColor: tone.textMuted,
      textColor: tone.text,
      collapsedTextColor: tone.text,
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      shape: const Border(),
      collapsedShape: const Border(),
    ),
    datePickerTheme: DatePickerThemeData(
      backgroundColor: tone.surface,
      surfaceTintColor: Colors.transparent,
      headerBackgroundColor: tone.surfaceAlt,
      headerForegroundColor: tone.text,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.sheet),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
      },
    ),
  );
}

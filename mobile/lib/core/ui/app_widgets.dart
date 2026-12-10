import 'package:flutter/material.dart';

import '../../theme.dart';

/// Pembungkus isi halaman: lebar nyaman di tablet/web, padding dan ritme sama
/// di semua layar. Semua layar baru memakai ini agar tidak ada lagi
/// `ListView(padding: EdgeInsets.all(20))` yang berbeda-beda.
class AppPage extends StatelessWidget {
  const AppPage({
    super.key,
    required this.children,
    this.padding = const EdgeInsets.fromLTRB(20, 8, 20, 32),
    this.maxWidth = 560,
    this.controller,
  });

  final List<Widget> children;
  final EdgeInsets padding;
  final double maxWidth;
  final ScrollController? controller;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: Alignment.topCenter,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: maxWidth),
        child: ListView(
          controller: controller,
          padding: padding,
          children: children,
        ),
      ),
    );
  }
}

/// Judul bagian dengan keterangan opsional dan aksi di kanan.
class SectionHeader extends StatelessWidget {
  const SectionHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
    this.topSpace = AppSpace.xl,
  });

  final String title;
  final String? subtitle;
  final Widget? action;
  final double topSpace;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Padding(
      padding: EdgeInsets.only(top: topSpace, bottom: AppSpace.md),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(color: tone.text),
                ),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(
                    subtitle!,
                    style: Theme.of(
                      context,
                    ).textTheme.bodySmall?.copyWith(color: tone.textMuted),
                  ),
                ],
              ],
            ),
          ),
          ?action,
        ],
      ),
    );
  }
}

/// Kartu datar bertepi. Varian `muted` dipakai untuk informasi pendukung,
/// `highlight` untuk satu hal yang perlu dibaca lebih dulu.
class AppCard extends StatelessWidget {
  const AppCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.variant = AppCardVariant.plain,
    this.onTap,
    this.semanticLabel,
  });

  final Widget child;
  final EdgeInsets padding;
  final AppCardVariant variant;
  final VoidCallback? onTap;
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final isMuted = variant == AppCardVariant.muted;
    final isHighlight = variant == AppCardVariant.highlight;

    final bgColor = isHighlight
        ? tone.tintBg
        : isMuted
        ? tone.surfaceAlt
        : tone.surface;
    final borderColor = isHighlight ? tone.tintBorder : tone.border;
    final content = Padding(padding: padding, child: child);

    final card = Material(
      color: bgColor,
      animationDuration: const Duration(milliseconds: 160),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadius.card),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: onTap == null
          ? content
          : InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(AppRadius.card),
              child: content,
            ),
    );

    if (onTap == null) return card;

    return Semantics(button: true, label: semanticLabel, child: card);
  }
}

enum AppCardVariant { plain, muted, highlight }

/// Catatan pendek dengan ikon. `warning` adalah bawaan karena sebagian besar
/// catatan produk menjelaskan batas data, bukan kesalahan sistem.
class AppNote extends StatelessWidget {
  const AppNote({
    super.key,
    required this.message,
    this.title,
    this.icon = Icons.info_outline_rounded,
    this.tone = AppNoteTone.warning,
  });

  final String message;
  final String? title;
  final IconData icon;
  final AppNoteTone tone;

  @override
  Widget build(BuildContext context) {
    final theme = AppTone.of(context);
    final (bg, border, fg) = switch (tone) {
      AppNoteTone.warning => (theme.tintBg, theme.tintBorder, theme.tintText),
      AppNoteTone.info => (theme.surfaceAlt, theme.border, theme.textSoft),
      AppNoteTone.positive => (
        theme.positiveBg,
        theme.positive.withValues(alpha: 0.3),
        theme.positive,
      ),
      AppNoteTone.danger => (
        theme.negativeBg,
        theme.negative.withValues(alpha: 0.3),
        theme.negative,
      ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(AppRadius.field),
        border: Border.all(color: border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 19, color: fg),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title != null) ...[
                  Text(
                    title!,
                    style: Theme.of(
                      context,
                    ).textTheme.titleSmall?.copyWith(color: fg, fontSize: 13.5),
                  ),
                  const SizedBox(height: 2),
                ],
                Text(
                  message,
                  style: Theme.of(
                    context,
                  ).textTheme.bodySmall?.copyWith(color: fg, height: 1.5),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

enum AppNoteTone { warning, info, positive, danger }

/// Label status kecil. Sengaja tanpa huruf kapital dan tanpa glow.
class StatusBadge extends StatelessWidget {
  const StatusBadge({
    super.key,
    required this.label,
    this.tone = StatusBadgeTone.neutral,
    this.icon,
  });

  final String label;
  final StatusBadgeTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    final (bg, fg) = switch (tone) {
      StatusBadgeTone.positive => (t.positiveBg, t.positive),
      StatusBadgeTone.negative => (t.negativeBg, t.negative),
      StatusBadgeTone.accent => (t.tintBg, t.tintText),
      StatusBadgeTone.neutral => (t.surfaceAlt, t.textMuted),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: fg,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

enum StatusBadgeTone { neutral, positive, negative, accent }

/// Grup menu profil: satu kartu, baris dipisah garis, ikon di kiri, chevron
/// hanya pada baris yang benar-benar punya tujuan.
class AppMenuGroup extends StatelessWidget {
  const AppMenuGroup({super.key, required this.children, this.title});

  final List<Widget> children;
  final String? title;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final rows = <Widget>[];
    for (var i = 0; i < children.length; i++) {
      if (i > 0) {
        rows.add(Divider(height: 1, indent: 52, color: tone.border));
      }
      rows.add(children[i]);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (title != null)
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 8),
            child: Text(
              title!,
              style: Theme.of(
                context,
              ).textTheme.labelMedium?.copyWith(color: tone.textMuted),
            ),
          ),
        Material(
          color: tone.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.card),
            side: BorderSide(color: tone.border),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(children: rows),
        ),
      ],
    );
  }
}

class AppMenuRow extends StatelessWidget {
  const AppMenuRow({
    super.key,
    required this.icon,
    required this.label,
    this.description,
    this.onTap,
    this.trailing,
    this.danger = false,
  });

  final IconData icon;
  final String label;
  final String? description;
  final VoidCallback? onTap;
  final Widget? trailing;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    final fg = danger ? t.negative : t.text;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: danger ? t.negative : t.textMuted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (description != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      description!,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: t.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 8),
            trailing ??
                (onTap == null
                    ? const SizedBox.shrink()
                    : Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                        color: t.textMuted,
                      )),
          ],
        ),
      ),
    );
  }
}

/// Baris pengaturan dengan sakelar nyata dan keterangan dampaknya.
class AppSwitchRow extends StatelessWidget {
  const AppSwitchRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onChanged,
    this.description,
  });

  final IconData icon;
  final String label;
  final String? description;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    return InkWell(
      onTap: () => onChanged(!value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            Icon(icon, size: 20, color: t.textMuted),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      color: t.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (description != null) ...[
                    const SizedBox(height: 1),
                    Text(
                      description!,
                      style: Theme.of(
                        context,
                      ).textTheme.bodySmall?.copyWith(color: t.textMuted),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 12),
            Switch.adaptive(value: value, onChanged: onChanged),
          ],
        ),
      ),
    );
  }
}

/// Keadaan kosong yang menyebut sebab dan langkah berikutnya, bukan sekadar
/// "tidak ada data".
class AppEmptyState extends StatelessWidget {
  const AppEmptyState({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
  });

  final IconData icon;
  final String title;
  final String message;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: t.surfaceAlt,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: t.border),
            ),
            child: Icon(icon, size: 26, color: t.textMuted),
          ),
          const SizedBox(height: 16),
          Text(
            title,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(color: t.text),
          ),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: t.textMuted, height: 1.55),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

/// Judul halaman di dalam konten (bukan AppBar), dipakai Beranda dan layar
/// yang tidak butuh tombol kembali.
class PageIntro extends StatelessWidget {
  const PageIntro({
    super.key,
    required this.title,
    this.eyebrow,
    this.subtitle,
    this.trailing,
  });

  final String title;
  final String? eyebrow;
  final String? subtitle;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (eyebrow != null) ...[
                Text(
                  eyebrow!,
                  style: Theme.of(
                    context,
                  ).textTheme.labelMedium?.copyWith(color: t.accent),
                ),
                const SizedBox(height: 4),
              ],
              Text(
                title,
                style: Theme.of(
                  context,
                ).textTheme.headlineMedium?.copyWith(color: t.text),
              ),
              if (subtitle != null) ...[
                const SizedBox(height: 6),
                Text(
                  subtitle!,
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: t.textMuted,
                    height: 1.55,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (trailing != null) ...[const SizedBox(width: 12), trailing!],
      ],
    );
  }
}

/// Tombol lebar penuh dengan tinggi sentuh yang aman.
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    this.onPressed,
    this.icon,
    this.loading = false,
    this.variant = AppButtonVariant.primary,
  });

  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool loading;
  final AppButtonVariant variant;

  @override
  Widget build(BuildContext context) {
    final child = loading
        ? SizedBox(
            width: 18,
            height: 18,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: variant == AppButtonVariant.primary
                  ? AppTone.of(context).onPrimary
                  : AppTone.of(context).accent,
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18),
                const SizedBox(width: 8),
              ],
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );

    if (variant == AppButtonVariant.outline) {
      return OutlinedButton(
        onPressed: loading ? null : onPressed,
        child: child,
      );
    }
    if (variant == AppButtonVariant.text) {
      return TextButton(onPressed: loading ? null : onPressed, child: child);
    }
    return FilledButton(onPressed: loading ? null : onPressed, child: child);
  }
}

enum AppButtonVariant { primary, outline, text }

/// Snackbar konsisten. `danger` untuk kegagalan, sisanya informasi netral.
void showAppSnackBar(
  BuildContext context,
  String message, {
  bool danger = false,
}) {
  final tone = AppTone.of(context);
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(
              danger ? Icons.error_outline_rounded : Icons.check_circle_outline,
              size: 18,
              color: danger ? tone.negative : tone.positive,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: TextStyle(color: tone.surface, fontSize: 13.5),
              ),
            ),
          ],
        ),
        backgroundColor: tone.text,
      ),
    );
}

/// Label kecil di atas bidang input.
class AppFieldLabel extends StatelessWidget {
  const AppFieldLabel({super.key, required this.label, this.hint});

  final String label;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    final t = AppTone.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Wrap(
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 6,
        children: [
          Text(
            label,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: t.text,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (hint != null) ...[
            Text(
              hint!,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: t.textMuted),
            ),
          ],
        ],
      ),
    );
  }
}

/// Latar dekoratif tipis khas laporan properti: garis kontur tanah yang
/// samar di bagian atas Beranda. Satu elemen saja, bukan pola di semua layar.
class ContourBackdrop extends StatelessWidget {
  const ContourBackdrop({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return CustomPaint(painter: _ContourPainter(tone.border), child: child);
  }
}

class _ContourPainter extends CustomPainter {
  _ContourPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color.withValues(alpha: 0.5)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    final path = Path()
      ..moveTo(-20, size.height * 0.6)
      ..cubicTo(
        size.width * 0.18,
        size.height * 0.34,
        size.width * 0.42,
        size.height * 0.92,
        size.width * 0.64,
        size.height * 0.6,
      )
      ..cubicTo(
        size.width * 0.8,
        size.height * 0.38,
        size.width * 0.9,
        size.height * 0.55,
        size.width + 20,
        size.height * 0.4,
      );
    canvas.drawPath(path, paint);

    final path2 = Path()
      ..moveTo(-20, size.height * 0.78)
      ..cubicTo(
        size.width * 0.2,
        size.height * 0.6,
        size.width * 0.4,
        size.height * 1.05,
        size.width * 0.66,
        size.height * 0.8,
      )
      ..cubicTo(
        size.width * 0.82,
        size.height * 0.62,
        size.width * 0.93,
        size.height * 0.75,
        size.width + 20,
        size.height * 0.62,
      );
    canvas.drawPath(path2, paint);
  }

  @override
  bool shouldRepaint(covariant _ContourPainter oldDelegate) =>
      oldDelegate.color != color;
}

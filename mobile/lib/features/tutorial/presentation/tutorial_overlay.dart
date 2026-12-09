import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../theme.dart';
import '../domain/tutorial_page.dart';
import '../domain/tutorial_target.dart';
import 'tutorial_anchors.dart';
import 'tutorial_content.dart';

/// Tampilkan panduan berurutan yang **menunjuk widget aslinya**.
///
/// Latar tidak lagi di-blur: layar tetap terlihat, hanya diberi scrim tipis
/// dengan lubang di sekitar widget target plus ring amber sebagai sorotan.
/// Kartu panduan diletakkan menempel di atas/bawah target, bukan di tengah
/// layar. Bila target tidak ada (mis. riwayat kosong atau panduan diputar dari
/// halaman lain), kartu jatuh ke tengah layar tanpa sorotan — tidak pernah
/// gagal tampil.
///
/// Pemanggil bertanggung jawab menandai panduan sebagai sudah dilihat setelah
/// fungsi ini selesai (lihat `TutorialGate`).
Future<void> showTutorialDialog(
  BuildContext context, {
  required TutorialPage page,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: false,
    barrierLabel: 'Panduan ${page.label}',
    barrierColor: Colors.transparent,
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (_, _, _) => _TutorialOverlay(page: page),
    transitionBuilder: (context, animation, secondaryAnimation, child) {
      final curved = CurvedAnimation(
        parent: animation,
        curve: Curves.easeOutCubic,
      );
      return FadeTransition(opacity: curved, child: child);
    },
  );
}

class _TutorialOverlay extends ConsumerStatefulWidget {
  const _TutorialOverlay({required this.page});

  final TutorialPage page;

  @override
  ConsumerState<_TutorialOverlay> createState() => _TutorialOverlayState();
}

class _TutorialOverlayState extends ConsumerState<_TutorialOverlay> {
  int _index = 0;

  List<TutorialStep> get _steps => tutorialContent[widget.page]!;

  bool get _isLast => _index == _steps.length - 1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _fokuskan());
  }

  GlobalKey _kunciUntuk(TutorialTarget target) =>
      ref.read(tutorialAnchorsProvider).keyFor(target);

  /// Posisi target di layar, atau null bila widgetnya belum/tidak terpasang.
  ///
  /// Target di cabang `StatefulShellRoute` yang tidak aktif tetap punya
  /// `RenderBox` (mis. panduan Beranda diputar ulang dari Profil), jadi
  /// `TickerMode` diperiksa: cabang tidak aktif dimatikan oleh go_router.
  /// Tanpa ini sorotan akan menunjuk koordinat layar lain.
  Rect? _rectUntuk(TutorialTarget target) {
    final ctx = _kunciUntuk(target).currentContext;
    if (ctx == null) return null;
    if (!TickerMode.valuesOf(ctx).enabled) return null;
    final obj = ctx.findRenderObject();
    if (obj is! RenderBox || !obj.hasSize) return null;
    return obj.localToGlobal(Offset.zero) & obj.size;
  }

  /// Geser halaman di belakang agar target terlihat sebelum diukur.
  ///
  /// Beranda dan Profil berupa daftar gulir, jadi target langkah ke-2/ke-3
  /// sering berada di luar layar. Tanpa ini kartu akan menempel di luar area.
  Future<void> _fokuskan() async {
    final ctx = _kunciUntuk(_steps[_index].target).currentContext;
    if (ctx == null || !TickerMode.valuesOf(ctx).enabled) return;
    await Scrollable.ensureVisible(
      ctx,
      alignment: 0.32,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    );
    if (mounted) setState(() {});
  }

  void _tutup() => Navigator.of(context).pop();

  void _lanjut() {
    if (_isLast) {
      _tutup();
      return;
    }
    setState(() => _index++);
    _fokuskan();
  }

  void _kembali() {
    if (_index == 0) return;
    setState(() => _index--);
    _fokuskan();
  }

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    final step = _steps[_index];
    final target = _rectUntuk(step.target);
    final media = MediaQuery.of(context);

    final padding = EdgeInsets.fromLTRB(
      16,
      media.padding.top + 16,
      16,
      media.padding.bottom + 16,
    );

    return Stack(
      children: [
        // Scrim tipis + lubang sorotan. Tanpa BackdropFilter: latar tetap
        // terbaca, sesuai permintaan agar fitur di belakang tidak "hilang".
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              painter: _SorotanPainter(
                hole: target,
                scrim: Colors.black.withValues(alpha: 0.16),
                ring: tone.accent,
              ),
            ),
          ),
        ),
        // Ketuk di luar kartu untuk menutup.
        Positioned.fill(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _tutup,
          ),
        ),
        Positioned.fill(
          child: CustomSingleChildLayout(
            delegate: _PosisiKartu(target: target, padding: padding),
            child: _KartuPanduan(
              page: widget.page,
              step: step,
              index: _index,
              total: _steps.length,
              onClose: _tutup,
              onBack: _index > 0 ? _kembali : null,
              onNext: _lanjut,
              isLast: _isLast,
            ),
          ),
        ),
      ],
    );
  }
}

/// Latar gelap tipis dengan lubang berbentuk rounded-rect di sekitar target.
class _SorotanPainter extends CustomPainter {
  _SorotanPainter({
    required this.hole,
    required this.scrim,
    required this.ring,
  });

  final Rect? hole;
  final Color scrim;
  final Color ring;

  static const _radius = 18.0;
  static const _longgar = 6.0;

  @override
  void paint(Canvas canvas, Size size) {
    final full = Path()..addRect(Offset.zero & size);
    final area = hole;

    if (area == null) {
      canvas.drawPath(full, Paint()..color = scrim);
      return;
    }

    final sorot = RRect.fromRectAndRadius(
      area.inflate(_longgar),
      const Radius.circular(_radius),
    );
    final lubang = Path()..addRRect(sorot);
    final tertutup = Path.combine(PathOperation.difference, full, lubang);
    canvas.drawPath(tertutup, Paint()..color = scrim);

    // Glow lembut lalu garis tegas, supaya target "menyala" tanpa menutupi.
    canvas.drawRRect(
      sorot,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = ring.withValues(alpha: 0.20),
    );
    canvas.drawRRect(
      sorot,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = ring.withValues(alpha: 0.95),
    );
  }

  @override
  bool shouldRepaint(_SorotanPainter old) =>
      old.hole != hole || old.scrim != scrim || old.ring != ring;
}

/// Menaruh kartu panduan di bawah target (default), lalu di atasnya, lalu di
/// sisi yang lebih lapang bila dua-duanya tidak cukup.
class _PosisiKartu extends SingleChildLayoutDelegate {
  _PosisiKartu({required this.target, required this.padding});

  final Rect? target;
  final EdgeInsets padding;

  static const _lebarMaks = 340.0;
  static const _jarak = 14.0;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final lebar = math.min(
      _lebarMaks,
      constraints.maxWidth - padding.horizontal,
    );
    final tinggi = constraints.maxHeight - padding.vertical;
    return BoxConstraints(
      maxWidth: lebar < 200 ? 200 : lebar,
      maxHeight: tinggi < 140 ? 140 : tinggi,
    );
  }

  @override
  Offset getPositionForChild(Size size, Size childSize) {
    final minX = padding.left;
    final maxX = math.max(minX, size.width - padding.right - childSize.width);
    final minY = padding.top;
    final maxY = math.max(
      minY,
      size.height - padding.bottom - childSize.height,
    );

    final area = target;
    if (area == null) {
      return Offset(
        (size.width - childSize.width) / 2,
        ((size.height - childSize.height) / 2).clamp(minY, maxY),
      );
    }

    final ruangBawah = size.height - padding.bottom - (area.bottom + _jarak);
    final ruangAtas = (area.top - _jarak) - padding.top;

    double y;
    if (ruangBawah >= childSize.height) {
      y = area.bottom + _jarak;
    } else if (ruangAtas >= childSize.height) {
      y = area.top - _jarak - childSize.height;
    } else if (ruangBawah >= ruangAtas) {
      y = area.bottom + _jarak;
    } else {
      y = area.top - _jarak - childSize.height;
    }

    return Offset(
      (area.center.dx - childSize.width / 2).clamp(minX, maxX),
      y.clamp(minY, maxY),
    );
  }

  @override
  bool shouldRelayout(_PosisiKartu old) =>
      old.target != target || old.padding != padding;
}

class _KartuPanduan extends StatelessWidget {
  const _KartuPanduan({
    required this.page,
    required this.step,
    required this.index,
    required this.total,
    required this.onClose,
    required this.onBack,
    required this.onNext,
    required this.isLast,
  });

  final TutorialPage page;
  final TutorialStep step;
  final int index;
  final int total;
  final VoidCallback onClose;
  final VoidCallback? onBack;
  final VoidCallback onNext;
  final bool isLast;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);

    return Material(
      color: tone.surface,
      elevation: 14,
      shadowColor: Colors.black.withValues(alpha: 0.22),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(color: tone.accent.withValues(alpha: 0.45)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: tone.tintBg,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(step.icon, color: tone.accent, size: 18),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Panduan ${page.label}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                          color: tone.textMuted,
                        ),
                      ),
                      const SizedBox(height: 1),
                      Text(
                        'Langkah ${index + 1} dari $total',
                        style: TextStyle(fontSize: 11, color: tone.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: onClose,
                  tooltip: 'Tutup',
                  visualDensity: VisualDensity.compact,
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(
                    minWidth: 32,
                    minHeight: 32,
                  ),
                  icon: Icon(
                    Icons.close_rounded,
                    color: tone.textMuted,
                    size: 20,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              step.title,
              style: TextStyle(
                fontSize: 16.5,
                fontWeight: FontWeight.w800,
                color: tone.text,
                height: 1.25,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              step.message,
              style: TextStyle(
                fontSize: 13,
                height: 1.45,
                color: tone.textSoft,
              ),
            ),
            const SizedBox(height: 14),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                _ProgressDots(count: total, index: index),
                // Tombol aksi boleh mengecil (bukan meluber) bila layar
                // sempit atau ukuran teks sistem diperbesar.
                Flexible(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: onClose,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                          ),
                          child: const Text('Lewati'),
                        ),
                        if (onBack != null)
                          IconButton(
                            onPressed: onBack,
                            tooltip: 'Kembali',
                            visualDensity: VisualDensity.compact,
                            padding: EdgeInsets.zero,
                            constraints: const BoxConstraints(
                              minWidth: 32,
                              minHeight: 32,
                            ),
                            icon: const Icon(
                              Icons.arrow_back_rounded,
                              size: 18,
                            ),
                          ),
                        const SizedBox(width: 4),
                        FilledButton(
                          onPressed: onNext,
                          style: FilledButton.styleFrom(
                            minimumSize: const Size(0, 36),
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            visualDensity: VisualDensity.compact,
                            textStyle: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          child: Text(isLast ? 'Selesai' : 'Lanjut'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ProgressDots extends StatelessWidget {
  const _ProgressDots({required this.count, required this.index});

  final int count;
  final int index;

  @override
  Widget build(BuildContext context) {
    final tone = AppTone.of(context);
    return Row(
      children: [
        for (var i = 0; i < count; i++) ...[
          AnimatedContainer(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOut,
            width: i == index ? 16 : 6,
            height: 6,
            decoration: BoxDecoration(
              color: i == index ? tone.accent : tone.border,
              borderRadius: BorderRadius.circular(99),
            ),
          ),
          if (i != count - 1) const SizedBox(width: 5),
        ],
      ],
    );
  }
}

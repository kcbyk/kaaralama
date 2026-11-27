import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../theme/app_theme.dart';

/// `.grid-bg` kareli defter arka planı (22x22 px ızgara)
class GridPaperBackground extends StatelessWidget {
  final Widget child;
  final bool showGrid;

  const GridPaperBackground({
    super.key,
    required this.child,
    this.showGrid = true,
  });

  @override
  Widget build(BuildContext context) {
    if (!showGrid) {
      return ColoredBox(color: AppTheme.paper, child: child);
    }
    return Stack(
      fit: StackFit.expand,
      children: [
        const RepaintBoundary(
          child: CustomPaint(painter: _GridPaperPainter()),
        ),
        child,
      ],
    );
  }
}

class _GridPaperPainter extends CustomPainter {
  const _GridPaperPainter();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = AppTheme.paper);
    final linePaint = Paint()
      ..color = AppTheme.grid
      ..strokeWidth = 1.0;

    const double step = 22.0;
    for (double x = 0; x <= size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), linePaint);
    }
    for (double y = 0; y <= size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), linePaint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// `.card` ve `.pop` kutusu
class KaralamaCard extends StatelessWidget {
  final Widget child;
  final bool pop;
  final double radius;
  final EdgeInsetsGeometry? padding;
  final Color backgroundColor;
  final Offset shadowOffset;

  const KaralamaCard({
    super.key,
    required this.child,
    this.pop = false,
    this.radius = 18,
    this.padding,
    this.backgroundColor = AppTheme.white,
    this.shadowOffset = const Offset(4, 4),
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppTheme.ink, width: 2),
        boxShadow: pop
            ? [
                BoxShadow(
                  color: AppTheme.ink,
                  offset: shadowOffset,
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: child,
    );
  }
}

/// `.btn`, `.btn.primary`, `.btn.big` basılma animasyonlu (translate 2px,2px) buton
class KaralamaButton extends StatefulWidget {
  final Widget child;
  final VoidCallback? onTap;
  final bool primary;
  final bool big;
  final double? height;
  final Color? backgroundColor;
  final double borderRadius;

  const KaralamaButton({
    super.key,
    required this.child,
    this.onTap,
    this.primary = false,
    this.big = false,
    this.height,
    this.backgroundColor,
    this.borderRadius = 14,
  });

  @override
  State<KaralamaButton> createState() => _KaralamaButtonState();
}

class _KaralamaButtonState extends State<KaralamaButton> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final enabled = widget.onTap != null;
    final h = widget.height ?? (widget.big ? 60.0 : 52.0);
    final r = widget.big ? 16.0 : widget.borderRadius;
    final bg = widget.backgroundColor ?? (widget.primary ? AppTheme.marker : AppTheme.white);
    final showShadow = widget.primary && !_pressed && enabled;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: enabled ? (_) => setState(() => _pressed = true) : null,
      onTapUp: enabled ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: enabled ? () => setState(() => _pressed = false) : null,
      onTap: enabled
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.5,
        child: Transform.translate(
          offset: _pressed ? const Offset(2, 2) : Offset.zero,
          child: Container(
            height: h,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadius.circular(r),
              border: Border.all(color: AppTheme.ink, width: 2),
              boxShadow: showShadow
                  ? const [
                      BoxShadow(
                        color: AppTheme.ink,
                        offset: Offset(4, 4),
                        blurRadius: 0,
                      ),
                    ]
                  : null,
            ),
            alignment: Alignment.center,
            child: DefaultTextStyle(
              style: TextStyle(
                fontFamily: 'BricolageGrotesque',
                color: AppTheme.ink,
                fontSize: widget.big ? 20 : 16,
                fontWeight: widget.primary ? FontWeight.w800 : FontWeight.w600,
              ),
              child: widget.child,
            ),
          ),
        ),
      ),
    );
  }
}

/// `.icon-btn` (44x44 kare yuvarlatılmış ikon butonu)
class KaralamaIconBtn extends StatefulWidget {
  final Widget icon;
  final VoidCallback? onTap;
  final String? tooltip;
  final double size;
  final bool circular;
  final bool active;

  const KaralamaIconBtn({
    super.key,
    required this.icon,
    this.onTap,
    this.tooltip,
    this.size = 44,
    this.circular = false,
    this.active = false,
  });

  @override
  State<KaralamaIconBtn> createState() => _KaralamaIconBtnState();
}

class _KaralamaIconBtnState extends State<KaralamaIconBtn> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final btn = GestureDetector(
      onTapDown: widget.onTap != null ? (_) => setState(() => _pressed = true) : null,
      onTapUp: widget.onTap != null ? (_) => setState(() => _pressed = false) : null,
      onTapCancel: widget.onTap != null ? () => setState(() => _pressed = false) : null,
      onTap: widget.onTap != null
          ? () {
              HapticFeedback.selectionClick();
              widget.onTap?.call();
            }
          : null,
      child: Container(
        width: widget.size,
        height: widget.size,
        decoration: BoxDecoration(
          color: widget.active
              ? AppTheme.marker
              : (_pressed ? AppTheme.paper : AppTheme.white),
          shape: widget.circular ? BoxShape.circle : BoxShape.rectangle,
          borderRadius: widget.circular ? null : BorderRadius.circular(12),
          border: Border.all(color: AppTheme.ink, width: 2),
        ),
        alignment: Alignment.center,
        child: widget.icon,
      ),
    );

    if (widget.tooltip != null) {
      return Tooltip(message: widget.tooltip!, child: btn);
    }
    return btn;
  }
}

/// `.av` baş harfli dairesel avatar
class KaralamaAvatar extends StatelessWidget {
  final String name;
  final int colorValue;
  final double size;
  final double fontSize;
  final double borderWidth;

  const KaralamaAvatar({
    super.key,
    required this.name,
    required this.colorValue,
    this.size = 32,
    this.fontSize = 14,
    this.borderWidth = 2,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: Color(colorValue),
        shape: BoxShape.circle,
        border: Border.all(color: AppTheme.ink, width: borderWidth),
      ),
      alignment: Alignment.center,
      child: Text(
        AppTheme.turkishInitial(name),
        style: TextStyle(
          fontSize: fontSize,
          fontWeight: FontWeight.w800,
          color: AppTheme.ink,
          height: 1.0,
        ),
      ),
    );
  }
}

/// `.timer` 56x56 dairesel SVG yay sayaç (index.html birebir)
class KaralamaTimer extends StatelessWidget {
  final ValueListenable<int> timeLeft;
  final ValueListenable<int> totalTime;

  const KaralamaTimer({
    super.key,
    required this.timeLeft,
    required this.totalTime,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 56,
      height: 56,
      child: ValueListenableBuilder<int>(
        valueListenable: timeLeft,
        builder: (context, left, _) {
          final total = math.max(1, totalTime.value);
          final progress = (left / total).clamp(0.0, 1.0);
          final arcColor = left <= 10
              ? AppTheme.red
              : (left <= 30 ? AppTheme.orange : AppTheme.blue);

          return CustomPaint(
            painter: _CircularTimerPainter(
              progress: progress,
              arcColor: arcColor,
            ),
            child: Center(
              child: Text(
                '$left',
                style: const TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: AppTheme.ink,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _CircularTimerPainter extends CustomPainter {
  final double progress;
  final Color arcColor;

  _CircularTimerPainter({required this.progress, required this.arcColor});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);

    // Dış beyaz daire + 2px ink kenarlık (r=24)
    canvas.drawCircle(center, 24, Paint()..color = AppTheme.white);
    canvas.drawCircle(
      center,
      24,
      Paint()
        ..color = AppTheme.ink
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );

    // İç gri halka (r=19, stroke=6)
    canvas.drawCircle(
      center,
      19,
      Paint()
        ..color = AppTheme.grid
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6,
    );

    // Renkli ilerleme yayı
    if (progress > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: 19),
        -math.pi / 2,
        2 * math.pi * progress,
        false,
        Paint()
          ..color = arcColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 6
          ..strokeCap = StrokeCap.round,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _CircularTimerPainter oldDelegate) {
    return oldDelegate.progress != progress || oldDelegate.arcColor != arcColor;
  }
}

/// Lobi "Karalama" sarı fosforlu kalem dalgası + başlık (`.brand`)
class KaralamaBrand extends StatelessWidget {
  const KaralamaBrand({super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(top: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  'assets/logo.png',
                  width: 56,
                  height: 56,
                  fit: BoxFit.cover,
                ),
              ),
              const SizedBox(width: 12),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned(
                    left: -4,
                    top: 38,
                    child: SizedBox(
                      width: 210,
                      height: 20,
                      child: CustomPaint(painter: const _MarkerWavePainter()),
                    ),
                  ),
                  const Text(
                    'Karalama',
                    style: TextStyle(
                      fontSize: 54,
                      height: 1.0,
                      fontWeight: FontWeight.w800,
                      letterSpacing: -2.0,
                      color: AppTheme.ink,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Karalama, çiz, bil.',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w400,
              color: AppTheme.inkSoft,
            ),
          ),
        ],
      ),
    );
  }
}

class _MarkerWavePainter extends CustomPainter {
  const _MarkerWavePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(4, 12)
      ..cubicTo(40, 4, 80, 18, 120, 9)
      ..cubicTo(160, 0, 190, 6, 206, 12);

    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.marker
        ..style = PaintingStyle.stroke
        ..strokeWidth = 16
        ..strokeCap = StrokeCap.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Kesikli alt çizgi (`2px dashed #7C89A6`) çizici
class DashedUnderlinePainter extends CustomPainter {
  final Color color;

  const DashedUnderlinePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.0;

    double x = 0;
    const dashW = 6.0;
    const gapW = 4.0;
    final y = size.height;
    while (x < size.width) {
      canvas.drawLine(Offset(x, y), Offset(math.min(x + dashW, size.width), y), paint);
      x += dashW + gapW;
    }
  }

  @override
  bool shouldRepaint(covariant DashedUnderlinePainter oldDelegate) =>
      oldDelegate.color != color;
}

/// Kelime seçme kartlarında ve çizim üst barında gerçek Wikipedia fotoğrafını gösteren Karalama kutusu
class WordPhotoThumb extends StatelessWidget {
  final String word;
  final String imageUrl;
  final double size;
  final double radius;
  final bool pop;
  final bool showZoomBadge;
  final VoidCallback? onTap;

  const WordPhotoThumb({
    super.key,
    required this.word,
    required this.imageUrl,
    this.size = 66,
    this.radius = 12,
    this.pop = false,
    this.showZoomBadge = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: AppTheme.paper,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: AppTheme.ink, width: 2),
        boxShadow: pop
            ? const [
                BoxShadow(
                  color: AppTheme.ink,
                  offset: Offset(2.5, 2.5),
                  blurRadius: 0,
                ),
              ]
            : null,
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular((radius - 2).clamp(2, 30)),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (imageUrl.isNotEmpty)
              Image.network(
                imageUrl,
                key: ValueKey(imageUrl),
                fit: BoxFit.cover,
                loadingBuilder: (context, child, loadingProgress) {
                  if (loadingProgress == null) return child;
                  return const Center(
                    child: SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2.2,
                        color: AppTheme.inkSoft,
                      ),
                    ),
                  );
                },
                errorBuilder: (_, _, _) => _WordFallbackBadge(word: word, size: size),
              )
            else
              _WordFallbackBadge(word: word, size: size),
            if (showZoomBadge)
              Positioned(
                right: 3,
                bottom: 3,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: AppTheme.white.withValues(alpha: 0.92),
                    shape: BoxShape.circle,
                    border: Border.all(color: AppTheme.ink, width: 1.4),
                  ),
                  child: const Icon(
                    Icons.zoom_in_rounded,
                    size: 12,
                    color: AppTheme.ink,
                  ),
                ),
              ),
          ],
        ),
      ),
    );

    if (onTap == null) return box;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () {
        HapticFeedback.selectionClick();
        onTap?.call();
      },
      child: box,
    );
  }
}

class _WordFallbackBadge extends StatelessWidget {
  final String word;
  final double size;

  const _WordFallbackBadge({required this.word, required this.size});

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppTheme.mePillBg,
      child: Center(
        child: Icon(
          Icons.image_outlined,
          size: (size * 0.42).clamp(16, 36),
          color: AppTheme.inkSoft,
        ),
      ),
    );
  }
}

/// Kelime fotoğrafını büyük olarak inceleme penceresi (Sadece çizer için!)
Future<void> showWordPhotoDialog(
  BuildContext context, {
  required String word,
  required String imageUrl,
  VoidCallback? onSelectWord,
}) async {
  await showDialog(
    context: context,
    builder: (ctx) => Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 340),
        child: KaralamaCard(
          pop: true,
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Çizim Referansı',
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.inkSoft,
                          ),
                        ),
                        Text(
                          AppTheme.turkishCapitalize(word),
                          style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                  KaralamaIconBtn(
                    size: 38,
                    onTap: () => Navigator.pop(ctx),
                    icon: const Icon(Icons.close_rounded, size: 20, color: AppTheme.ink),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              AspectRatio(
                aspectRatio: 1.08,
                child: WordPhotoThumb(
                  word: word,
                  imageUrl: imageUrl,
                  size: 260,
                  radius: 16,
                ),
              ),
              const SizedBox(height: 14),
              if (onSelectWord != null)
                KaralamaButton(
                  primary: true,
                  height: 50,
                  onTap: () {
                    Navigator.pop(ctx);
                    onSelectWord();
                  },
                  child: const Text('Bu kelimeyi seç'),
                )
              else
                KaralamaButton(
                  primary: true,
                  height: 48,
                  onTap: () => Navigator.pop(ctx),
                  child: const Text('Çizime dön'),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

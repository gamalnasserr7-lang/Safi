import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'app_theme.dart';

/// خلفية الهوية: شبكة نجوم ثمانية بخطوط ذهبية رقيقة، مرسومة بالكود.
class PatternBackground extends StatelessWidget {
  const PatternBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: SafiColors.background,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -1.1),
            radius: 1.1,
            colors: [Color(0x1AFFC61A), Color(0x000A0D0C)],
          ),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: [
            const Positioned.fill(child: CustomPaint(painter: _StarLatticePainter())),
            Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    SafiColors.background.withValues(alpha: 0.10),
                    SafiColors.background.withValues(alpha: 0.55),
                    SafiColors.background.withValues(alpha: 0.88),
                  ],
                  stops: const [0, 0.55, 1],
                ),
              ),
            ),
          ),
            child,
          ],
        ),
      ),
    );
  }
}

class _StarLatticePainter extends CustomPainter {
  const _StarLatticePainter();

  @override
  void paint(Canvas canvas, Size size) {
    const cell = 96.0;
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = const Color(0xFFD8B45A).withValues(alpha: 0.15);

    for (double y = -cell; y < size.height + cell; y += cell) {
      for (double x = -cell; x < size.width + cell; x += cell) {
        _drawStar(canvas, Offset(x + cell / 2, y + cell / 2), 22, paint);
        _drawStar(canvas, Offset(x, y), 22, paint);
      }
    }
  }

  void _drawStar(Canvas canvas, Offset center, double radius, Paint paint) {
    final path = Path();
    for (var i = 0; i < 16; i++) {
      final angle = (math.pi / 8) * i - math.pi / 2;
      final r = i.isEven ? radius : radius * 0.52;
      final point = center + Offset(math.cos(angle) * r, math.sin(angle) * r);
      if (i == 0) {
        path.moveTo(point.dx, point.dy);
      } else {
        path.lineTo(point.dx, point.dy);
      }
    }
    path.close();
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

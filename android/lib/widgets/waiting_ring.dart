import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// الحلقة الذهبية الناقصة اللي بتلف بهدوء: علامة الانتظار في التطبيق كله.
///
/// نفس الحركة في البحث، وفي تجهيز الفيديو، وفي البحث عن ترجمة — الشكل واحد
/// عشان العين تعرف إن دي «حاجة بتشتغل» من غير ما تقرا كلام.
class WaitingRing extends StatefulWidget {
  const WaitingRing({super.key, this.size = 22, this.icon, this.animate = true});

  final double size;
  final IconData? icon;

  /// الحركة بتتوقف في الاختبارات اللي بتصوّر إطار ثابت.
  final bool animate;

  @override
  State<WaitingRing> createState() => _WaitingRingState();
}

class _WaitingRingState extends State<WaitingRing> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: widget.size,
      height: widget.size,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) => CustomPaint(
          painter: _RingPainter(progress: _controller.value),
          child: widget.icon == null
              ? null
              : Center(child: Icon(widget.icon, size: widget.size * 0.32, color: SafiColors.gold)),
        ),
      ),
    );
  }
}

/// حلقة ناقصة بتلف، ونقطة صغيرة بتتنفّس في اتجاه معاكس.
class _RingPainter extends CustomPainter {
  const _RingPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - (size.width * 0.05).clamp(1.5, 3.0);
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.045).clamp(1.6, 2.4)
      ..color = SafiColors.gold.withValues(alpha: 0.16);
    canvas.drawCircle(center, radius, track);

    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = (size.width * 0.05).clamp(1.8, 2.6)
      ..strokeCap = StrokeCap.round
      ..color = SafiColors.gold.withValues(alpha: 0.85);
    final start = progress * 2 * math.pi - 1.2;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), start, 1.5, false, arc);

    final dotAngle = -progress * 2 * math.pi;
    final dotCenter = Offset(
      center.dx + radius * 0.62 * math.cos(dotAngle),
      center.dy + radius * 0.62 * math.sin(dotAngle),
    );
    canvas.drawCircle(
      dotCenter,
      (size.width * 0.035).clamp(1.4, 2.4),
      Paint()..color = SafiColors.gold.withValues(alpha: 0.55),
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter oldDelegate) => oldDelegate.progress != progress;
}

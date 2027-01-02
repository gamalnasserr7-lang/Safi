import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// هالة دهبية بتتنفّس حوالين الحلقة: الحركة بتقول «فيه شغل بيحصل» من غير
/// ما تلف حاجة تانية حوالين الحلقة نفسها.
///
/// الرسم رخيص عن قصد: دايرة متدرجة واحدة بتتغيّر شفافيتها وحجمها، مفيش
/// blur ولا shader، فمابتاكلش من الموبايل الضعيف.
class BusyHalo extends StatefulWidget {
  const BusyHalo({super.key, this.size = 108, this.animate = true});

  final double size;
  final bool animate;

  @override
  State<BusyHalo> createState() => _BusyHaloState();
}

class _BusyHaloState extends State<BusyHalo> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2400),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final t = _controller.value;
            final alpha = 0.10 + 0.14 * t;
            return DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: <Color>[
                    SafiColors.gold.withValues(alpha: alpha),
                    SafiColors.gold.withValues(alpha: 0.0),
                  ],
                  stops: const <double>[0.15, 1],
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}

/// تلات نقط دهبية بتضيء بالدور: نفس لغة الحلقة، وبتقرا كإن فيه حاجة
/// بتتكتب أو بتتحضّر، مش دايرة بتلف وبس.
class BusyDots extends StatefulWidget {
  const BusyDots({super.key, this.count = 3, this.size = 5, this.gap = 6, this.animate = true});

  final int count;
  final double size;
  final double gap;
  final bool animate;

  @override
  State<BusyDots> createState() => _BusyDotsState();
}

class _BusyDotsState extends State<BusyDots> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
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
    return IgnorePointer(
      child: SizedBox(
        height: widget.size,
        child: AnimatedBuilder(
          animation: _controller,
          builder: (context, _) {
            final dots = <Widget>[];
            for (var index = 0; index < widget.count; index++) {
              // كل نقطة متأخرة عن اللي قبلها بتلت دورة: موجة واضحة.
              final phase = (_controller.value - index * 0.22) % 1.0;
              final lift = (math.sin(phase * math.pi * 2) + 1) / 2;
              dots.add(
                Padding(
                  padding: EdgeInsetsDirectional.only(start: index == 0 ? 0 : widget.gap),
                  child: Container(
                    width: widget.size,
                    height: widget.size,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: SafiColors.gold.withValues(alpha: 0.22 + 0.68 * lift),
                    ),
                  ),
                ),
              );
            }
            return Row(mainAxisSize: MainAxisSize.min, children: dots);
          },
        ),
      ),
    );
  }
}


/// الإيموجي اللي بيمثل «استنى شوية» 🤌: بيتنفّس لفوق ولوط بحركة صغيرة
/// وبطيئة، ومن غير أي دوران.
///
/// الشكل من خط Noto Emoji الأحادي اللي جوّه التطبيق، مش إيموجي النظام:
/// إيموجي النظام ملوّن، والملوّن مش بياخد لون النص، فكان هيطلع بلونه
/// الافتراضي وسط واجهة دهبية. الخط الأحادي بيتلوّن بالدهبي عادي، ونفس
/// الشكل على كل جهاز.
class BusyEmoji extends StatefulWidget {
  const BusyEmoji({super.key, this.emoji = '\u{1F90C}', this.size = 44, this.animate = true});

  final String emoji;
  final double size;
  final bool animate;

  @override
  State<BusyEmoji> createState() => _BusyEmojiState();
}

class _BusyEmojiState extends State<BusyEmoji> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );

  @override
  void initState() {
    super.initState();
    if (widget.animate) _controller.repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          // منحنى ناعم في الطرفين: مفيش وقفة مفاجئة ولا رجّة.
          final t = Curves.easeInOut.transform(_controller.value);
          final lift = -3.0 * t;
          final scale = 0.97 + 0.06 * t;
          return Transform.translate(
            offset: Offset(0, lift),
            child: Transform.scale(scale: scale, child: child),
          );
        },
        child: Text(
          widget.emoji,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'NotoEmoji',
            fontSize: widget.size,
            height: 1.1,
            color: SafiColors.gold,
          ),
        ),
      ),
    );
  }
}

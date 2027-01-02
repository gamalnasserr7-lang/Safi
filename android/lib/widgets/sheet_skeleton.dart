import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// هيكل الشيت وهو بيجهّز: صفوف جودات وصف ترجمة على شكل أماكن فاضية، وعليها
/// لمعة ذهبية بتعدّي بهدوء، وسطر بيقول إيه اللي بيحصل. الغرض إن الشاشة تبان
/// شغّالة ومقصودة، مش واقفة.
class SheetSkeleton extends StatefulWidget {
  const SheetSkeleton({super.key, this.label = 'بنجهّز الفيديو…', this.rows = 3});

  final String label;
  final int rows;

  @override
  State<SheetSkeleton> createState() => _SheetSkeletonState();
}

class _SheetSkeletonState extends State<SheetSkeleton> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1600),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        // لمعة واحدة بتعدّي من الشمال لليمين في كل دورة.
        final shift = _controller.value * 2.2 - 0.6;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 6, 16, 10),
              child: Row(
                children: <Widget>[
                  const SizedBox(
                    width: 13,
                    height: 13,
                    child: CircularProgressIndicator(strokeWidth: 1.8, color: SafiColors.gold),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    widget.label,
                    style: const TextStyle(fontSize: 11.5, color: SafiColors.muted),
                  ),
                ],
              ),
            ),
            for (var index = 0; index < widget.rows; index++)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                child: _bar(height: 64, shift: shift),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
              child: _bar(height: 44, shift: shift, radius: 14),
            ),
          ],
        );
      },
    );
  }

  Widget _bar({required double height, required double shift, double radius = 18}) {
    return Container(
      height: height,
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.035),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: SafiColors.edge),
        gradient: LinearGradient(
          begin: Alignment(-1.2 + shift, 0),
          end: Alignment(1.2 + shift, 0),
          colors: const <Color>[
            Color(0x00FFFFFF),
            Color(0x14E4B65C),
            Color(0x00FFFFFF),
          ],
          stops: const <double>[0.35, 0.5, 0.65],
        ),
      ),
    );
  }
}

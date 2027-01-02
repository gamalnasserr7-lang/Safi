import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// توقيع التطبيق في آخر «عن التطبيق»: «Made by» باللاتيني، وجنبه لوحة ذهبية
/// فيها اسم صاحب التطبيق بالعربي، بإطار رفيع وعلامات أركان هندسية.
class CreditRow extends StatelessWidget {
  const CreditRow({super.key, this.name = 'Gamal Nasser Gamal'});

  final String name;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        textDirection: TextDirection.ltr,
        children: <Widget>[
          const Text(
            'Made by',
            style: TextStyle(fontSize: 10.5, color: SafiColors.muted, letterSpacing: 0.6),
          ),
          const SizedBox(width: 9),
          _CreditPlate(name: name),
        ],
      ),
    );
  }
}

/// لوحة الاسم في التوقيع: مستطيل ذهبي رفيع الحواف، وعليه علامات أركان
/// هندسية زي نمط الخلفية — إطار خفيف، مش برواز تقيل.
class _CreditPlate extends StatelessWidget {
  const _CreditPlate({required this.name});

  final String name;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _CornerMarksPainter(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
        decoration: BoxDecoration(
          color: SafiColors.gold.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.55), width: 0.9),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          textDirection: TextDirection.rtl,
          children: <Widget>[
            // الاسم بالإنجليزي: لوحة بحجم الاسم نفسه (mainAxisSize.min) مش
            // عرض ثابت، فالإطار بيقعد حوالي الحروف.
            Text(
              name,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: SafiColors.gold,
                letterSpacing: 0.4,
                height: 1.2,
              ),
            ),
            const SizedBox(width: 6),
            const _CreditDiamond(),
          ],
        ),
      ),
    );
  }
}

/// معيّن صغير بين الاسم وحرف اللوحة: زخرفة هندسية بسيطة.
class _CreditDiamond extends StatelessWidget {
  const _CreditDiamond();

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.785398, // ٤٥ درجة
      child: Container(
        width: 4.5,
        height: 4.5,
        decoration: BoxDecoration(
          color: SafiColors.gold.withValues(alpha: 0.65),
          borderRadius: BorderRadius.circular(1),
        ),
      ),
    );
  }
}

/// علامات الأركان: أربع شرطات ذهبية قصيرة على الزوايا.
class _CornerMarksPainter extends CustomPainter {
  const _CornerMarksPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = SafiColors.gold.withValues(alpha: 0.85)
      ..strokeWidth = 1.1
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    const len = 5.0;
    const inset = 1.4;
    // يمين فوق ويسار تحت: علامتين بس، خفيف ومش مزدحم.
    canvas.drawLine(const Offset(inset, inset + len), const Offset(inset, inset), paint);
    canvas.drawLine(const Offset(inset, inset), const Offset(inset + len, inset), paint);
    canvas.drawLine(
        Offset(size.width - inset - len, size.height - inset), Offset(size.width - inset, size.height - inset), paint);
    canvas.drawLine(
        Offset(size.width - inset, size.height - inset), Offset(size.width - inset, size.height - inset - len), paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

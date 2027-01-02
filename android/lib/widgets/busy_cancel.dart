import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// علامة الإلغاء في حالات الانتظار: X صغيرة في ركن الكارت.
///
/// الشكل واحد في التجهيز والبحث والترجمة، عشان العين تعرف إن دي «تقدر
/// تسيب الانتظار» من غير ما تقرا كلمة. مساحة الدوس ٤٤×٤٤ مهما كان حجم
/// العلامة، عشان الإصبع يلاقيها من أول مرة.
class BusyCancel extends StatelessWidget {
  const BusyCancel({super.key, required this.onCancel, this.size = 16});

  final VoidCallback onCancel;

  /// حجم العلامة نفسها. مساحة الدوس بتفضل ٤٤×٤٤.
  final double size;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'إلغاء',
      child: GestureDetector(
        onTap: onCancel,
        behavior: HitTestBehavior.opaque,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Center(
            child: Icon(
              Icons.close,
              size: size,
              color: SafiColors.gold,
            ),
          ),
        ),
      ),
    );
  }
}

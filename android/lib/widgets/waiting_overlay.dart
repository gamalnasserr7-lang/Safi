import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'busy_cancel.dart';
import 'busy_pulse.dart';

/// بلوك انتظار مموّه في نص الشاشة: نفس عيلة «بنجهّز الفيديو».
///
/// سبينر دهب وسطر واحد بيقول بنعمل إيه. مفيش أي زرار: ده انتظار، بيقفل
/// لوحده أول ما الإجابة توصل أو الطلب يفشل برسالته.
class WaitingOverlay extends StatelessWidget {
  const WaitingOverlay({super.key, required this.label, this.onCancel, this.cancelLabel = 'إلغاء'});

  final String label;

  /// لما يكون موجود، الانتظار بيقدر يتوقف: زرار صغير جوّه البلوك نفسه، من
  /// غير حوار جديد. المستخدم اللي غيّر رأيه مابيتسجنش قصاد شاشة واقفة.
  final VoidCallback? onCancel;
  /// محفوظة للتوافق: العلامة بقت X في الركن، والنص مش بيتعرض.
  final String cancelLabel;

  @override
  Widget build(BuildContext context) {
    // Material عشان النص ياخد خط التطبيق من الثيم: البلوك مش جوّه Material
    // افتراضيًا، فبدون كده الحروف العربية بتطلع مربعات.
    return Material(
      type: MaterialType.transparency,
      child: Stack(
        children: <Widget>[
          // الستارة: تمويه مش سواد. الشاشة وراها باينة، والتدرّج بيلطّف
          // الحواف بدل ما يغطّي كل حاجة بلون واحد غامق.
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: const DecoratedBox(
                decoration: BoxDecoration(
                  gradient: RadialGradient(
                    colors: <Color>[Color(0x33000000), Color(0x8A000000)],
                    radius: 0.95,
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 46),
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
              decoration: BoxDecoration(
                color: const Color(0xF214161A),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: SafiColors.gold.withValues(alpha: 0.38)),
                boxShadow: const <BoxShadow>[BoxShadow(color: SafiColors.glow, blurRadius: 28)],
              ),
              child: Stack(
                children: <Widget>[
                  Padding(
                    // مساحة لعلامة الإلغاء في الركن، عشان النص مايدخلش تحتها.
                    padding: EdgeInsetsDirectional.only(end: onCancel != null ? 34 : 0),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        SizedBox(
                          width: 44,
                          height: 44,
                          child: Stack(
                            alignment: Alignment.center,
                            children: const <Widget>[
                              BusyHalo(size: 44),
                              BusyEmoji(size: 22),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        Flexible(
                          child: Text(
                            label,
                            style: TextStyle(fontSize: 12.5, height: 1.5, color: SafiColors.text),
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (onCancel != null)
                    PositionedDirectional(
                      top: -10,
                      end: -10,
                      child: BusyCancel(onCancel: onCancel!),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

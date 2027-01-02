import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';
import 'busy_cancel.dart';
import 'busy_pulse.dart';

/// بلوك مموّه في وسط الشاشة وهو بيجهّز الفيديو.
///
/// مش سبينر: حلقة ذهبية ناقصة بتلف بهدوء، بنفس شكل الانتظار في البحث وفي
/// الترجمة، وسطر بيقول إيه اللي بيحصل. بيقفل لوحده أول ما البيانات توصل، أو
/// بعد ١٠ ثواني والشيت بيكمّل بهيكل متحرك.
class PreparingOverlay extends StatefulWidget {
  const PreparingOverlay({
    super.key,
    this.label = 'بنجهّز الفيديو… اصبر شوية',
    this.onCancel,
  });

  final String label;

  /// «إلغاء»: يقفل الانتظار ويسيب المحرك يبطّل. من غيره المستخدم اللي غيّر
  /// رأيه بيستنى لحد ما المهلة تخلص.
  final VoidCallback? onCancel;

  @override
  State<PreparingOverlay> createState() => _PreparingOverlayState();
}

class _PreparingOverlayState extends State<PreparingOverlay> {
  @override
  Widget build(BuildContext context) {
    // Material عشان النص ياخد خط التطبيق من الثيم: الحوار مش جوّه Material
    // افتراضيًا، فبدون كده الحروف العربية بتطلع مربعات.
    return Material(
      type: MaterialType.transparency,
      child: Center(
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 46),
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 18),
        decoration: BoxDecoration(
          color: const Color(0xF214161A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.38)),
          boxShadow: const <BoxShadow>[BoxShadow(color: SafiColors.glow, blurRadius: 28)],
        ),
        child: Stack(
          children: <Widget>[
            Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                // هالة بتتنفّس حوالين الحلقة، والحلقة بتلف: حركتين
                // مختلفتين، الاتنين دهب على أسود.
                // الإيموجي 🤌 بيتنفّس جوّه هالة دهبية. الحركة صغيرة وبطيئة،
                // والشكل نفسه من خط إيموجي النظام.
                SizedBox(
                  width: 108,
                  height: 108,
                  child: Stack(
                    alignment: Alignment.center,
                    children: const <Widget>[
                      BusyHalo(size: 108),
                      BusyEmoji(size: 44),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  widget.label,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                      fontSize: 12.5, fontWeight: FontWeight.w700, color: SafiColors.text),
                ),
                const SizedBox(height: 4),
                const Text(
                  'ثواني ويكون جاهز',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 10.5, color: SafiColors.muted),
                ),
                const SizedBox(height: 10),
                const BusyDots(),
              ],
            ),
            // علامة الإلغاء في ركن الكارت: نفس العلامة في الحالات التلاتة.
            if (widget.onCancel != null)
              PositionedDirectional(
                top: -8,
                end: -12,
                child: BusyCancel(onCancel: widget.onCancel!),
              ),
          ],
        ),
      ),
      ),
    );
  }
}

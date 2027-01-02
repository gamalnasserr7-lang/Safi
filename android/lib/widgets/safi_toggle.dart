import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// مفتاح صغير بألوان التطبيق: مقفول رمادي، مفتوح دهب.
class SafiToggle extends StatelessWidget {
  const SafiToggle({
    super.key,
    required this.on,
    required this.onChanged,
    this.semanticKey,
  });

  final bool on;
  final ValueChanged<bool> onChanged;

  /// مفتاح للاختبارات، بدل ما ندوّر على الشكل.
  final Key? semanticKey;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      toggled: on,
      child: InkWell(
        key: semanticKey,
        onTap: () => onChanged(!on),
        borderRadius: BorderRadius.circular(999),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          curve: Curves.easeOut,
          // المفتاح بقى أكبر: المستخدم قال إن الأشكال صغيرة والفرق بين
          // الحالتين كان بيتقري بالعافية.
          width: 58,
          height: 34,
          padding: const EdgeInsets.all(4),
          // المفتوح دهب ممتلئ وحوافه دهب: في ١٤٩ كان لسه بيتقري مقفول في
          // سكرين شوت المستخدم، فالحالة بقت أوضح (حشو + إطار + علامة صح).
          decoration: BoxDecoration(
            color: on ? SafiColors.gold : Colors.white.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: on
                  ? SafiColors.gold
                  : Colors.white.withValues(alpha: 0.22),
              width: 1,
            ),
            boxShadow: on
                ? const [
                    BoxShadow(
                      color: Color(0x55E4B65C),
                      blurRadius: 6,
                      spreadRadius: 0.5,
                    ),
                  ]
                : null,
          ),
          child: AnimatedAlign(
            duration: const Duration(milliseconds: 160),
            curve: Curves.easeOut,
            alignment: on ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
            child: Container(
              width: 26,
              height: 26,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: on
                    ? const Color(0xFF14100A)
                    : Colors.white.withValues(alpha: 0.55),
              ),
              child: on
                  ? const Icon(
                      Icons.check_rounded,
                      size: 17,
                      color: SafiColors.gold,
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

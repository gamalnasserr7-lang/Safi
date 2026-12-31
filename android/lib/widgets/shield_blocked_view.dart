/// شاشة «اتقِ الله»: اللي بتظهر بدل أي سبينر أو انتظار لما المستخدم
/// يكتب أو يلزق حاجة محجوبة.
///
/// الشاشة هادية ومحترمة: عنوان، آية بتشكيلها الصح، سطر بيقول إن ده لمنفعته،
/// وزرار «رجوع» بيفضي الحقل وبيرجع من غير أي نداء شبكة.
library;

import 'package:flutter/material.dart';

import '../services/shield_filter.dart';
import '../theme/app_theme.dart';

/// الآية اللي بتتعرض. التحقق حرف بحرف من المصحف (سورة النور ٢٤:٣٠).
const String shieldAyah =
    'قُل لِّلْمُؤْمِنِينَ يَغُضُّوا مِنْ أَبْصَارِهِمْ وَيَحْفَظُوا فُرُوجَهُمْ';
const String shieldAyahSource = 'سورة النور · ٢٤:٣٠';

class ShieldBlockedView extends StatelessWidget {
  const ShieldBlockedView({
    super.key,
    required this.onBack,
    this.reason = ShieldReason.term,
    this.compact = false,
  });

  /// رجوع: بيفضي الحقل وبيرجع. مفيش أي نداء شبكة هنا.
  final VoidCallback onBack;

  final ShieldReason reason;

  /// نسخة مختصرة للاستخدام جوه مساحة صغيرة.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        key: const ValueKey<String>('shield-blocked'),
        padding: EdgeInsets.symmetric(
          horizontal: 22,
          vertical: compact ? 18 : 30,
        ),
        decoration: BoxDecoration(
          color: SafiColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.35)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: SafiColors.gold.withValues(alpha: 0.14),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.shield_outlined,
                    size: 18,
                    color: SafiColors.gold,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text(
                    'اتقِ الله',
                    key: ValueKey<String>('shield-title'),
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w900,
                      color: SafiColors.gold,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: SafiColors.line),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    shieldAyah,
                    key: ValueKey<String>('shield-ayah'),
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      fontSize: 16,
                      height: 1.9,
                      fontWeight: FontWeight.w600,
                      color: SafiColors.text,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    shieldAyahSource,
                    textAlign: TextAlign.center,
                    style: SafiText.meta,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            Text(
              reason == ShieldReason.domain
                  ? 'الرابط ده مش من الأماكن اللي صافي بيفتحها. الحجب ده لمنفعتك، ومفيش حاجة اتحمّلت ولا اتبعتت.'
                  : 'البحث ده اتوقف قبل ما يتبعت لأي حاجة. الحجب ده لمنفعتك، ومفيش حاجة اتحمّلت ولا اتبعتت.',
              key: const ValueKey<String>('shield-note'),
              style: SafiText.meta.copyWith(height: 1.7),
            ),
            const SizedBox(height: 18),
            SizedBox(
              height: 44,
              child: FilledButton(
                key: const ValueKey<String>('shield-back'),
                onPressed: onBack,
                style: FilledButton.styleFrom(
                  backgroundColor: SafiColors.gold,
                  foregroundColor: const Color(0xFF1A1206),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: 'Noto Sans Arabic',
                    fontFamilyFallback: kFontFallback,
                    fontSize: 13,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: const Text('رجوع'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}


/// الشاشة الكاملة: بتتفتح فوق أي حاجة، و«رجوع» فيها بيرجع من غير أي طلب.
class ShieldReminderScreen extends StatelessWidget {
  const ShieldReminderScreen({super.key, required this.reason});

  final ShieldReason reason;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(20),
            child: ShieldBlockedView(
              reason: reason,
              onBack: () => Navigator.of(context).maybePop(),
            ),
          ),
        ),
      ),
    );
  }
}

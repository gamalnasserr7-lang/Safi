import 'package:material_ui/material_ui.dart';

/// توقيع التطبيق في آخر «عن التطبيق»: صورة واحدة فيها «Made by» والاسم.
///
/// قبل كده كان سطر نص: كلمة «Made by» ولوحة ذهبية بالاسم مرسومة بالإيد.
/// الصورة دي جاية من صاحب التطبيق، ومقصوصة على الحبر وبخلفية شفافة، عشان
/// تقعد على خلفية الشاشة (#0A0B0D) من غير ما تبان لوحة سوداء حواليها.
class CreditBanner extends StatelessWidget {
  const CreditBanner({super.key});

  /// مفتاح ثابت: الاختبارات بتدور على الصورة بيه بدل نص مش موجود بقى.
  static const Key bannerKey = ValueKey<String>('credit-banner');

  static const String assetPath = 'assets/images/credit_banner.png';

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 6),
      child: Center(
        // عرض محدود: على شاشة ضيقة بتاخد العرض المتاح، وعلى تاب أو شاشة
        // عريضة مابتتمطش لعرض الشاشة كله.
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Semantics(
            image: true,
            label: 'صنع جمال ناصر جمال',
            child: Image.asset(
              assetPath,
              key: bannerKey,
              width: double.infinity,
              fit: BoxFit.contain,
              filterQuality: FilterQuality.medium,
              excludeFromSemantics: true,
            ),
          ),
        ),
      ),
    );
  }
}

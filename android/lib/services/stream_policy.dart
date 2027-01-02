/// سياسة اختيار رابط التشغيل.
///
/// يوتيوب بيطلب PO Token من عميل `web` لطلبات الفيديو، ومابيطلبهوش من
/// android_vr ولا tv. يعني الرابط الجاي من web أقل ثقة: ممكن يرجّع 403 وقت
/// التشغيل بعد استخراج ناجح. السياسة هنا:
///  ١) android_vr/tv هما المصدر المفضّل.
///  ٢) web بديل مش ندّ: بيتشغّل بس لما مفيش رابط صالح من المفضّل.
///  ٣) أي رابط مش صالح (سكيم غريب، من غير مضيف، فاضي) بيتشيل قبل الاختيار.
library;

import 'url_validator.dart';

enum StreamOrigin { preferred, fallback }

/// القايمة المفضّلة: العميلين اللي يوتيوب مابيطلبش منهم PO Token لطلبات
/// الفيديو. دي نفس القايمة في YtdlpPlugin.clientChain.
const String preferredClients = 'android_vr,tv';

/// البديل الوحيد: web. بيتشغّل لما المفضّل يفشل، وأقل ثقة منه.
const String webClients = 'web';

/// إعادة الاستخراج بعد 403 وقت التشغيل: بنطلب العميل التاني.
String alternativeClientsFor(String clientSet) {
  return originForClientSet(clientSet) == StreamOrigin.fallback
      ? preferredClients
      : webClients;
}

/// المصدر من مجموعة العملاء اللي جابت الاستخراج.
///
/// `web` و`web_safari` و`web_embedded` كلهم عيلة web، فأي واحد فيهم = بديل.
StreamOrigin originForClientSet(String clientSet) {
  final text = clientSet.toLowerCase();
  if (text.split(',').any((part) => part.trim().startsWith('web'))) {
    return StreamOrigin.fallback;
  }
  return StreamOrigin.preferred;
}

/// مرشّح واحد للتشغيل: رابط ومجموعة العملاء اللي جابته.
class StreamCandidate {
  const StreamCandidate({
    required this.url,
    required this.clientSet,
    this.label = '',
  });

  final String url;
  final String clientSet;
  final String label;

  StreamOrigin get origin => originForClientSet(clientSet);
}

/// بيختار الرابط اللي يتشغّل من بين مرشّحين.
///
/// الترتيب: المفضّل الصالح الأول، وبعده البديل الصالح. الرابط غير الصالح
/// بيخرج من الاختيار خالص — مش بنسلّمه للمشغّل عشان يجرب حظه.
StreamCandidate? chooseStream(List<StreamCandidate> candidates) {
  StreamCandidate? fallback;
  for (final candidate in candidates) {
    if (!UrlValidator.isPlayableStream(candidate.url)) continue;
    if (candidate.origin == StreamOrigin.preferred) return candidate;
    fallback ??= candidate;
  }
  return fallback;
}

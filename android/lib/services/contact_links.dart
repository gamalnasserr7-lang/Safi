import 'app_launcher.dart';

/// طرق التواصل مع مطوّر صافي.
///
/// كل حاجة محلية: الزرار بيفتح تطبيق المحادثة اللي على الجهاز وخلاص — مفيش أي
/// طلب شبكة من التطبيق نفسه، ومفيش تتبّع ولا إحصاء.
class ContactLinks {
  const ContactLinks._();

  /// رقم واتساب المطوّر (بصيغة دولية بدون +).
  static const String whatsapp = 'https://wa.me/201029306603';

  /// واتساب: الطريق الأسرع.
  static const ContactTarget whatsappTarget = ContactTarget(url: whatsapp);

  /// بيفتح الوجهة، وبيرجّع false لو الجهاز مش قادر يفتحها.
  static Future<bool> open(ContactTarget target) => AppLauncher.open(target.url);
}

/// وجهة واحدة: رابط بيتفتح في تطبيق المحادثة اللي على الجهاز.
class ContactTarget {
  const ContactTarget({required this.url});

  final String url;
}

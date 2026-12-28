/// تحويل أي خطأ من المحرك أو الشبكة لجملة واحدة مفهومة للمستخدم.
///
/// القاعدة اللي المستخدم قالها بنفسه: مفيش اسم استثناء ولا كلمة تقنية على
/// الشاشة. كل خطأ بيطلع في واحد من خمس جمل بس، والتفاصيل الخام بتفضل في
/// تقرير التشخيص اللي بيتبعت من صفحة الأدمن.
library;

const String noInternetMessage = 'مفيش نت. اتأكد من الاتصال وجرّب تاني.';
const String unsupportedLinkMessage = 'الرابط ده مش مدعوم. جرّب رابط فيديو تاني.';
const String restrictedVideoMessage = 'الفيديو ده خاص أو مقيّد، مش هقدر أوصله.';
const String tooSlowMessage =
    'يوتيوب مش بيرد على الطلب. الاتصال بطيء أو محجوب، جرّب شبكة تانية.';
const String genericEngineMessage = 'حصلت مشكلة وأنا بجيب الفيديو. جرّب تاني بعد شوية.';

/// بيشيل أي «اسم كلاس: » من أول الرسالة (IllegalStateException: …).
String stripErrorPrefix(String raw) {
  final text = raw.trim();
  final match = RegExp(r'^[A-Za-z_][A-Za-z0-9_.$]*(Exception|Error|Failure)\s*:\s*').firstMatch(text);
  return match == null ? text : text.substring(match.end).trim();
}

/// الجملة اللي المستخدم يشوفها بدل نص الخطأ.
String humanEngineError(String? raw) {
  final text = stripErrorPrefix(raw ?? '').toLowerCase();
  if (text.isEmpty) return genericEngineMessage;

  bool has(List<String> needles) => needles.any(text.contains);

  // «مش قادر أوصل» الأول: دي مشكلة اتصال، مش بطء.
  //
  // ملاحظة مهمة: «timed out» لوحدها مش بالضرورة شبكة مقطوعة — ممكن يكون
  // السيرفر بطيء. عشان كده اللي فيه «connection» أو DNS بيتحسب شبكة،
  // والمهلة المجردة بتتحسب بطء (تحت). والمحرك بقى بيبعت NO_NETWORK بنفسه
  // لما الشبكة مش متحققة، فالحالة دي مابتوصلش هنا أصلًا.
  if (has(const <String>[
    'no internet',
    'no address associated',
    'unable to resolve host',
    'failed host lookup',
    'getaddrinfo',
    'network is unreachable',
    'network unreachable',
    'connection refused',
    'connection reset',
    'connection timed out',
    'connection aborted',
    'socket',
    'temporary failure in name resolution',
    'مفيش نت',
  ])) {
    return noInternetMessage;
  }
  // مهلة من غير سبب اتصال: السيرفر بطيء، مش الشبكة مقطوعة.
  if (has(const <String>['timed out', 'timeout'])) {
    return tooSlowMessage;
  }
  if (has(const <String>['unsupported url', 'is not a valid url', 'no video formats found', 'unable to extract'])) {
    return unsupportedLinkMessage;
  }
  if (has(const <String>[
    'private video',
    'video unavailable',
    'members-only',
    'members only',
    'age-restricted',
    'age restricted',
    'sign in to confirm',
    'not available in your country',
    'geo restricted',
    'has been removed',
  ])) {
    return restrictedVideoMessage;
  }
  if (has(const <String>['وقت أطول', 'أخد وقت', 'too long'])) {
    return tooSlowMessage;
  }
  return genericEngineMessage;
}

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
// يوتيوب رفض الطلب نفسه (تحقق/حجب). الجملة دي مابتظهرش غير بعد ما كل
// خيارات التطبيق تتجرّب وتفشل — مش بعد أول محاولة.
const String rejectedMessage = 'يوتيوب رفض الطلب.';
// الاستخراج نجح فعلًا، بس مفيش جودة واحدة تتشغّل أو تتنزّل.
const String noFormatsMessage = 'الفيديو ده مافيهوش جودة تشتغل أو تتنزّل.';

/// بيشيل أي «اسم كلاس: » من أول الرسالة (IllegalStateException: …).
String stripErrorPrefix(String raw) {
  final text = raw.trim();
  final match = RegExp(r'^[A-Za-z_][A-Za-z0-9_.$]*(Exception|Error|Failure)\s*:\s*').firstMatch(text);
  return match == null ? text : text.substring(match.end).trim();
}

/// الجملة اللي المستخدم يشوفها بدل نص الخطأ.
String humanEngineError(String? raw, {String? kind}) {
  // النوع اللي جاي من المحرك بيحكم الأول: كل حالة ليها جملتها، مش «بطء»
  // للكل. لو مفيش نوع، بنرجع لتحليل النص زي الأول.
  switch (kind) {
    case 'REJECTED':
    // أنواع الرفض الصريحة: 403، 429، throttle، login required، توكن ناقص.
    // كلها يوتيوب رافض يخدم الطلب، فالجملة واحدة للمستخدم. التفصيل بيفضل
    // في سجل التشخيص (ProbeFailure.describe).
    case 'HTTP_403':
    case 'HTTP_429':
    case 'THROTTLED':
    case 'LOGIN_REQUIRED':
    case 'PO_TOKEN':
    // JS_CHALLENGE: البوابة طلبت تشغيل جافاسكريبت (nsig / player js).
    // نفس معنى الرفض من ناحية المستخدم، والتفصيل في تقرير التشخيص.
    case 'JS_CHALLENGE':
      return rejectedMessage;
    // خطأ من سيرفر يوتيوب نفسه: مش مشكلة اتصال المستخدم.
    case 'HTTP_5XX':
      return genericEngineMessage;
    // الشبكة موجودة والاسم مش بيتحل: نفس «مفيش نت» من ناحية المستخدم.
    case 'DNS':
      return noInternetMessage;
    case 'NO_FORMATS':
      return noFormatsMessage;
    case 'UNAVAILABLE':
      return restrictedVideoMessage;
    case 'NO_NETWORK':
      return noInternetMessage;
    case 'TIMEOUT':
      return tooSlowMessage;
  }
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

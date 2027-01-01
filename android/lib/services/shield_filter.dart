/// درع صافي: فلتر محتوى محلي، بيشتغل قبل أي نداء شبكة وبصفر تأخير.
///
/// القواعد اللي الكود ملتزم بيها:
/// - مفيش أي كلمة محجوبة أو نص مستخدم في أي لوج. القرار بيرجع بوليان وسببه
///   نوعه بس (كلمة أو نطاق)، مش الكلمة نفسها.
/// - مطابقة على حدود الكلمة، مش substring: «class» مش هتتحجب عشان فيها حاجة.
/// - التطبيع للمطابقة بس: الشكل اللي بيتعرض للمستخدم مايتغيّرش أبدًا.
/// - سياق حميد (طبّي/أكاديمي/فتوى/أخبار/تعافي) بيمنع الحجب.
library;

import 'dart:convert';

/// سبب الحجب — النوع بس، من غير الكلمة.
enum ShieldReason { none, term, domain }

/// نتيجة الفحص.
class ShieldVerdict {
  const ShieldVerdict(this.blocked, this.reason);

  final bool blocked;
  final ShieldReason reason;

  static const ShieldVerdict clear = ShieldVerdict(false, ShieldReason.none);
}

/// كلمات السياق الحميد: لو موجودة، الاستعلام بيمرّ حتى لو فيه كلمة في القاموس.
/// (سؤال طبّي أو فتوى أو خبر مش مدخل محرّم.)
const List<String> benignContext = <String>[
  'طبي', 'طبية', 'طب', 'علاج', 'مرض', 'أعراض', 'اعراض', 'تشخيص', 'صحة',
  'فتوى', 'حكم', 'شرع', 'شرعي', 'دين', 'إسلام', 'اسلام', 'توبة',
  'خبر', 'أخبار', 'اخبار', 'دراسة', 'بحث', 'تعليم', 'مدرسة', 'جامعة',
  'تعافي', 'إدمان', 'ادمان', 'توعية', 'وقاية', 'حماية', 'أطفال', 'اطفال',
  'medical', 'health', 'treatment', 'symptom', 'diagnosis', 'clinic',
  'fatwa', 'ruling', 'islamic', 'religion', 'repentance',
  'news', 'study', 'research', 'academic', 'education', 'school',
  'recovery', 'addiction', 'awareness', 'prevention', 'protection', 'child',
];

/// قاموس الكلمات: عربي + إنجليزي + فرانكو. مختصر ومقصود.
const List<String> blockedTerms = <String>[
  // عربي
  'سكس', 'سيكس', 'اباحي', 'إباحي', 'اباحية', 'إباحية', 'عاهرة', 'شرموطة',
  'قحبة', 'قحب', 'نيك', 'منيك', 'شهواني', 'شهوانية', 'مثير للشهوة',
  'جنس صريح', 'جنسية صريحة', 'افلام سكس', 'فيلم سكس', 'مقاطع سكس',
  'صور عارية', 'عارية تماما', 'عاري تماما', 'تحرش جنسي صريح',
  // إنجليزي
  'porn', 'porno', 'pornography', 'xxx', 'sex', 'sexual', 'sexy',
  'nude', 'nudes', 'naked', 'nsfw', 'hentai', 'onlyfans', 'escort',
  'blowjob', 'handjob', 'anal', 'orgasm', 'masturbation', 'masturbate',
  'cumshot', 'milf', 'camgirl', 'stripper', 'erotic', 'erotica',
  // فرانكو
  'seks', 'siks', 'nyak', 'neek', 'kos', 'koss', 'zobr', 'zob',
  'sharmota', 'sharmoota', '3ahira', 'ahira', 'manyak', 'manyouk',
];

/// نطاقات البالغين: مطابقة على الهوست والسب-دومين بالظبط، مش على أي جزء
/// من الرابط (عشان «notporn.com» مايتحجبش بالغلط، و«x.pornhub.com» يتحجب).
const List<String> blockedHosts = <String>[
  'pornhub.com', 'xvideos.com', 'xnxx.com', 'xhamster.com', 'redtube.com',
  'youporn.com', 'spankbang.com', 'brazzers.com', 'onlyfans.com',
  'chaturbate.com', 'livejasmin.com', 'stripchat.com', 'bongacams.com',
  'cam4.com', 'motherless.com', 'txxx.com', 'beeg.com', 'tnaflix.com',
  'eporner.com', 'hqporner.com', 'sex.com', 'xnxx.tv', 'porn.com',
];

/// حروف التشكيل والتطويل والمحارف الصفرية.
final RegExp _diacritics = RegExp('[\u064B-\u065F\u0670\u0640\u200B-\u200F\uFEFF]');
final RegExp _nonWord = RegExp(r'[^0-9a-z\u0600-\u06FF]+');

/// تطبيع للمطابقة فقط: توحيد الألف والياء والتاء المربوطة، شيل التشكيل
/// والتطويل والمحارف الصفرية، تحويل الفواصل لمسافة، ضغط الحروف المكررة.
String shieldNormalise(String input) {
  var text = input.toLowerCase();
  text = text.replaceAll(_diacritics, '');
  // أ إ آ ← ا
  text = text.replaceAll(RegExp('[\u0623\u0625\u0622]'), '\u0627');
  // ى ← ي
  text = text.replaceAll('\u0649', '\u064A');
  // ة ← ه (للمطابقة بس)
  text = text.replaceAll('\u0629', '\u0647');
  // ؤ ← و، ئ ← ي
  text = text.replaceAll('\u0624', '\u0648');
  text = text.replaceAll('\u0626', '\u064A');
  // الفواصل والرموز بتبقى مسافة، فـ«س.ك.س» بتبقى «س ك س»... وبعدين
  // بنشيل المسافات بين حروف عربية مفردة عشان تبقى كلمة واحدة.
  text = text.replaceAll(_nonWord, ' ');
  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  // ضغط الحروف المكررة كلمة كلمة: الكلمة الطويلة بتترجع لحرف واحد
  // (sexxx → sex، سكككس → سكس)، والقصيرة بتترجع لحرفين (xxx → xx) عشان
  // حرف واحد مايبقاش مطابقة لأي كلمة فيها الحرف ده.
  final words = text.split(' ');
  for (var i = 0; i < words.length; i++) {
    final word = words[i];
    if (word.length < 3) continue;
    final target = word.length >= 5 ? 1 : 2;
    words[i] = word.replaceAllMapped(
      RegExp('(.)\\1{${target == 1 ? 1 : 2},}'),
      (match) => List<String>.filled(target, match.group(1)!).join(),
    );
  }
  return words.join(' ');
}

/// نسخة «ليت» للاتيني: p0rn و s3x و n1ke. بتتحسب كنسخة تانية للمطابقة بس،
/// عشان الأرقام في الكلام العادي (mp3، 4k) ماتبوظش التطبيع الأساسي.
final Map<String, String> _leet = <String, String>{
  '0': 'o', '1': 'i', '3': 'e', '4': 'a', '5': 's', '7': 't', '8': 'b',
  '9': 'g', '@': 'a', r'$': 's', '!': 'i', '|': 'l',
};

String _leetVariant(String normalised) {
  if (normalised.isEmpty) return '';
  final buffer = StringBuffer();
  for (final rune in normalised.runes) {
    final char = String.fromCharCode(rune);
    buffer.write(_leet[char] ?? char);
  }
  return buffer.toString();
}

/// فك ترميز النسبة المئوية بهدوء.
///
/// مابنستعملش Uri.decodeComponent: بيرمي على أي بايت مش UTF-8 سليم، وساعتها
/// النص كله بيرجع مشفّر ومفيش مطابقة. هنا بنجمع بايتات %XX المتتالية وبنفكها
/// UTF-8، وأي حاجة مش سليمة بتتساب زي ما هي.
String _percentDecoded(String text) {
  // تمريرتين بالكتير: تمريرة بتفك %D8%B3، والتانية بتفك اللي كان %25D8
  // (ترميز مزدوج). أكتر من كده بيبقى فك ترميز على نص المستخدم من غير دليل،
  // وبيلفّ على نفسه لو الناتج فيه % برضه.
  var current = text;
  for (var pass = 0; pass < 2; pass++) {
    if (!current.contains('%')) break;
    final next = _percentPass(current);
    if (next == current) break;
    current = next;
  }
  return current;
}

/// تمريرة فك ترميز واحدة.
String _percentPass(String text) {
  final pattern = RegExp(r'(?:%[0-9A-Fa-f]{2})+');
  return text.replaceAllMapped(pattern, (match) {
    final chunk = match.group(0)!;
    final bytes = <int>[];
    for (var i = 0; i < chunk.length; i += 3) {
      bytes.add(int.parse(chunk.substring(i + 1, i + 3), radix: 16));
    }
    try {
      return utf8.decode(bytes);
    } catch (_) {
      return chunk;
    }
  });
}

/// كلمة شكلها معرّف مش كلمة: ١١ حرف أو أكتر من [A-Za-z0-9_-]، وفيها رقم أو
/// حروف كبيرة وصغيرة مع بعض. معرّفات يوتيوب (١١ حرف base64url) بتقع هنا،
/// ومطابقة الكلمات عليها كانت بتحجب روابط سليمة بالغلط.
bool _looksOpaque(String word) {
  if (word.length < 11) return false;
  if (!RegExp(r'^[A-Za-z0-9_-]+$').hasMatch(word)) return false;
  final hasDigit = word.contains(RegExp(r'[0-9]'));
  final mixedCase = word != word.toLowerCase() && word != word.toUpperCase();
  return hasDigit || mixedCase;
}

/// المطابقة على الكلمات بس: المعرّفات الغامضة بتتشال من النص قبل المطابقة،
/// وده بيحصل للروابط بس — الكلام العادي (بحث/عنوان) بيتفحص كله.
String _dropOpaque(String normalised, Set<String> opaque) {
  if (opaque.isEmpty) return normalised;
  final words = _tokens(normalised).where((w) => !opaque.contains(w));
  return words.join(' ');
}

/// كلمات النص بعد التطبيع.
List<String> _tokens(String normalised) =>
    normalised.isEmpty ? const <String>[] : normalised.split(' ');

/// نسخة «ملتصقة»: بتشيل المسافات بين الحروف المفردة عشان «س ك س» تبقى «سكس».
String _glued(String normalised) {
  final words = _tokens(normalised);
  if (words.isEmpty) return '';
  final out = <String>[];
  final buffer = StringBuffer();
  for (final word in words) {
    if (word.length == 1) {
      buffer.write(word);
    } else {
      if (buffer.isNotEmpty) {
        out.add(buffer.toString());
        buffer.clear();
      }
      out.add(word);
    }
  }
  if (buffer.isNotEmpty) out.add(buffer.toString());
  return out.join(' ');
}

bool _hasBenignContext(String normalised) {
  for (final word in benignContext) {
    final normalisedWord = shieldNormalise(word);
    if (normalisedWord.isEmpty) continue;
    if (RegExp('(^| )${RegExp.escape(normalisedWord)}( |\$)')
        .hasMatch(normalised)) {
      return true;
    }
  }
  return false;
}

/// النطاق من نص المستخدم: بيرجّع الهوست بس لو المدخل رابط، وإلا فاضي.
String shieldHostOf(String input) {
  // النقطة اليونيكود والنقطة في آخر النطاق: pornhub.com. و pornhub。com
  // بيفضلوا نفس النطاق عند المتصفح، فلازم يتقروا هنا كمان.
  final text = _percentDecoded(input)
      .trim()
      .toLowerCase()
      .replaceAll(RegExp('[\u3002\uFF0E\uFF61]'), '.')
      .replaceAll(RegExp(r'\.+$'), '');
  if (text.isEmpty) return '';
  var candidate = text;
  if (!candidate.contains('://')) {
    // "pornhub.com" لوحدها نطاق برضه، مش لازم بروتوكول ولا شرطة.
    final bare = candidate.split('/').first;
    final looksHost = RegExp(r'^[a-z0-9-]+(\.[a-z0-9-]+)+$').hasMatch(bare);
    if (!looksHost) return '';
    candidate = 'http://$candidate';
  }
  final uri = Uri.tryParse(candidate);
  if (uri == null) return '';
  var host = uri.host.toLowerCase();
  // pornhub.com. نفس pornhub.com عند المتصفح.
  host = host.replaceAll(RegExp(r'\.+$'), '');
  if (host.isEmpty) return '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// فك ليبل punycode (اللي بعد `xn--`) بالقواعد القياسية.
///
/// من غير الفك ده، نطاق عربي مكتوب `xn--...` بيعدّي: شكله معرّف غامض
/// فبيتشال من مطابقة الكلمات، ومابيساويش أي نطاق في القايمة.
String? _punycodeLabel(String input) {
  const int base = 36;
  const int tMin = 1;
  const int tMax = 26;
  const int skew = 38;
  const int damp = 700;
  const int initialBias = 72;
  const int initialN = 128;

  final output = <int>[];
  var index = 0;
  var rest = input;
  final delimiter = rest.lastIndexOf('-');
  if (delimiter > 0) {
    for (var i = 0; i < delimiter; i++) {
      final code = rest.codeUnitAt(i);
      if (code >= 0x80) return null;
      output.add(code);
    }
    rest = rest.substring(delimiter + 1);
  }

  int digitValue(int code) {
    if (code >= 0x30 && code <= 0x39) return code - 22;
    if (code >= 0x41 && code <= 0x5A) return code - 0x41;
    if (code >= 0x61 && code <= 0x7A) return code - 0x61;
    return base;
  }

  var n = initialN;
  var i = 0;
  var bias = initialBias;
  var position = 0;
  while (position < rest.length) {
    final oldI = i;
    var w = 1;
    for (var k = base;; k += base) {
      if (position >= rest.length) return null;
      final digit = digitValue(rest.codeUnitAt(position++));
      if (digit >= base) return null;
      if (digit > (0x7FFFFFFF - i) ~/ w) return null;
      i += digit * w;
      final t = k <= bias ? tMin : (k >= bias + tMax ? tMax : k - bias);
      if (digit < t) break;
      if (w > 0x7FFFFFFF ~/ (base - t)) return null;
      w *= base - t;
    }
    final length = output.length + 1;
    var delta = oldI == 0 ? (i - oldI) ~/ damp : (i - oldI) ~/ 2;
    delta += delta ~/ length;
    var k = 0;
    while (delta > ((base - tMin) * tMax) ~/ 2) {
      delta ~/= base - tMin;
      k += base;
    }
    bias = k + ((base - tMin + 1) * delta) ~/ (delta + skew);
    n += i ~/ length;
    i %= length;
    if (n > 0x10FFFF) return null;
    output.insert(i, n);
    i++;
  }
  return String.fromCharCodes(output);
}

/// الهوست بعد فك أي ليبل `xn--` فيه. بيرجّع نفس الهوست لو مفيش punycode.
String _hostDecoded(String host) {
  if (!host.contains('xn--')) return host;
  final labels = host.split('.');
  final out = <String>[];
  for (final label in labels) {
    if (label.startsWith('xn--')) {
      final decoded = _punycodeLabel(label.substring(4));
      out.add(decoded ?? label);
    } else {
      out.add(label);
    }
  }
  return out.join('.');
}

/// الهوست ده محجوب؟ (مطابقة على الهوست أو السب-دومين بالظبط)
bool isBlockedHost(String host) {
  if (host.isEmpty) return false;
  var clean = host.toLowerCase().replaceAll(RegExp(r'\.+$'), '');
  if (clean.startsWith('www.')) clean = clean.substring(4);
  // نسخة الليت كمان: p0rnhub.com و xv1deos.com. والنسخة المفكوكة من
  // punycode كمان، عشان المتصفح اللي بيبعت الهوست بصيغة xn-- مايعدّيش.
  final decoded = _hostDecoded(clean);
  final variants = <String>{
    clean,
    _leetVariant(clean),
    if (decoded != clean) decoded,
    if (decoded != clean) _leetVariant(decoded),
  };
  for (final candidate in variants) {
    for (final blocked in blockedHosts) {
      if (candidate == blocked || candidate.endsWith('.$blocked')) return true;
    }
  }
  return false;
}

/// الفحص الكامل: نطاق الأول (أسرع وأدق)، وبعده الكلمات.
ShieldVerdict shieldCheck(String input) {
  // النص بيفك ترميزه قبل أي حاجة: p%6Frnhub.com و س%20ك%20س.
  final text = _percentDecoded(input.trim());
  if (text.isEmpty) return ShieldVerdict.clear;

  final host = shieldHostOf(text);
  if (host.isNotEmpty && isBlockedHost(host)) {
    return const ShieldVerdict(true, ShieldReason.domain);
  }
  // نطاق مكتوب punycode بيتفك ويتفحص بالاسم اللي بيمثله فعلًا.
  final decodedHost = _hostDecoded(host);
  if (decodedHost != host && isBlockedHost(decodedHost)) {
    return const ShieldVerdict(true, ShieldReason.domain);
  }

  var normalised = shieldNormalise(text);
  if (normalised.isEmpty) return ShieldVerdict.clear;
  if (_hasBenignContext(normalised)) return ShieldVerdict.clear;

  // في الروابط: المعرّفات الغامضة (base64url) وقيم الاستعلام المشفّرة
  // بتتشال من المطابقة. مطابقة الكلمات عليها كانت بتحجب روابط سليمة.
  if (host.isNotEmpty) {
    final opaque = <String>{};
    for (final raw in text.split(RegExp(r'[^A-Za-z0-9_-]+'))) {
      if (_looksOpaque(raw)) opaque.add(raw.toLowerCase());
    }
    normalised = _dropOpaque(normalised, opaque);
    if (normalised.isEmpty) return ShieldVerdict.clear;
  }

  final glued = _glued(normalised);
  // نسخة الليت: p0rn و s3x. بتتقارن مع الاتنين، ومابتغيّرش النص الأساسي.
  final leet = _leetVariant(normalised);
  final leetGlued = leet == normalised ? glued : _glued(leet);
  // الهوست المفكوك (punycode) بيتفحص بكلمات القاموس كمان: الليبل الغامض
  // بيتشال من المطابقة، فمن غير السطر ده نطاق عربي محجوب كان بيعدّي.
  final decodedHostText =
      decodedHost != host && decodedHost.isNotEmpty ? shieldNormalise(decodedHost) : '';
  final haystacks = <String>[
    normalised,
    glued,
    leet,
    leetGlued,
    if (decodedHostText.isNotEmpty) decodedHostText,
  ];
  for (final term in blockedTerms) {
    final normalisedTerm = shieldNormalise(term);
    // مصطلح قصير أوي بعد التطبيع (حرف/حرفين) مالوش قيمة مطابقة: بيحجب
    // كلام عادي فيه الحرف ده.
    if (normalisedTerm.length < 2) continue;
    final pattern = RegExp(
      '(^| )${RegExp.escape(normalisedTerm)}( |\$)',
    );
    for (final haystack in haystacks) {
      if (pattern.hasMatch(haystack)) {
        return const ShieldVerdict(true, ShieldReason.term);
      }
    }
  }
  return ShieldVerdict.clear;
}

/// فلترة اقتراحات يوتيوب: أي اقتراح فيه حاجة محجوبة بيتشال قبل العرض.
List<String> scrubSuggestions(List<String> suggestions) {
  if (suggestions.isEmpty) return const <String>[];
  final out = <String>[];
  for (final suggestion in suggestions) {
    if (shieldCheck(suggestion).blocked) continue;
    out.add(suggestion);
  }
  return out;
}

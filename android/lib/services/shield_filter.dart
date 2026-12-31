/// درع صافي: فلتر محتوى محلي، بيشتغل قبل أي نداء شبكة وبصفر تأخير.
///
/// القواعد اللي الكود ملتزم بيها:
/// - مفيش أي كلمة محجوبة أو نص مستخدم في أي لوج. القرار بيرجع بوليان وسببه
///   نوعه بس (كلمة أو نطاق)، مش الكلمة نفسها.
/// - مطابقة على حدود الكلمة، مش substring: «class» مش هتتحجب عشان فيها حاجة.
/// - التطبيع للمطابقة بس: الشكل اللي بيتعرض للمستخدم مايتغيّرش أبدًا.
/// - سياق حميد (طبّي/أكاديمي/فتوى/أخبار/تعافي) بيمنع الحجب.
library;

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
  final text = input.trim().toLowerCase();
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
  final host = uri.host.toLowerCase();
  if (host.isEmpty) return '';
  return host.startsWith('www.') ? host.substring(4) : host;
}

/// الهوست ده محجوب؟ (مطابقة على الهوست أو السب-دومين بالظبط)
bool isBlockedHost(String host) {
  if (host.isEmpty) return false;
  final clean = host.startsWith('www.') ? host.substring(4) : host;
  for (final blocked in blockedHosts) {
    if (clean == blocked || clean.endsWith('.$blocked')) return true;
  }
  return false;
}

/// الفحص الكامل: نطاق الأول (أسرع وأدق)، وبعده الكلمات.
ShieldVerdict shieldCheck(String input) {
  final text = input.trim();
  if (text.isEmpty) return ShieldVerdict.clear;

  final host = shieldHostOf(text);
  if (host.isNotEmpty && isBlockedHost(host)) {
    return const ShieldVerdict(true, ShieldReason.domain);
  }

  final normalised = shieldNormalise(text);
  if (normalised.isEmpty) return ShieldVerdict.clear;
  if (_hasBenignContext(normalised)) return ShieldVerdict.clear;

  final glued = _glued(normalised);
  for (final term in blockedTerms) {
    final normalisedTerm = shieldNormalise(term);
    // مصطلح قصير أوي بعد التطبيع (حرف/حرفين) مالوش قيمة مطابقة: بيحجب
    // كلام عادي فيه الحرف ده.
    if (normalisedTerm.length < 2) continue;
    final pattern = RegExp(
      '(^| )${RegExp.escape(normalisedTerm)}( |\$)',
    );
    if (pattern.hasMatch(normalised) || pattern.hasMatch(glued)) {
      return const ShieldVerdict(true, ShieldReason.term);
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

import 'subtitles.dart';

/// نص الترجمة الكامل: فقرات مقروءة، مش سطور ترجمة ورا بعضها.
///
/// القاعدة: نصوص السطور بتتلزق في فقرة واحدة (سطر جديد جوه السطر بيتحوّل
/// مسافة، والمسافات المكررة بتتقفل). فقرة جديدة بتبدأ لما يحصل سكوت
/// ثانيتين أو أكتر بين سطرين، أو بعد ما الفقرة تاخد ٣-٤ جمل كاملة.
class Transcript {
  const Transcript({
    required this.title,
    this.arabic = const <Cue>[],
    this.original = const <Cue>[],
    this.originalLabel = '',
    this.arabicBody,
    this.originalBody,
    this.platform = '',
    this.durationSeconds = 0,
    this.savedAt,
    this.translated = true,
  });

  /// المنصة اللي الفيديو جاي منها («يوتيوب»، «فيسبوك» …).
  final String platform;

  /// مدة الفيديو بالثواني، لو معروفة.
  final int durationSeconds;

  /// تاريخ الحفظ. null معناه «النهارده» وقت الكتابة.
  final DateTime? savedAt;

  /// الترجمة دي مترجمة ولا النص أصلي؟ بيحدد شكل سطر اللغة في الترويسة.
  final bool translated;

  /// نص جاهز اتقرا من ملف `.txt` (فقرات جاهزة) بدل السطور. لما يبقى موجود
  /// هو المصدر، والسطور بتبقى فاضية.
  final String? arabicBody;
  final String? originalBody;

  final String title;

  /// الترجمة المترجمة (لو حصلت ترجمة فعلًا).
  final List<Cue> arabic;

  /// نص الفيديو الأصلي.
  final List<Cue> original;

  /// لغة النص الأصلي بالعربي، زي «إنجليزي».
  final String originalLabel;

  String get arabicText =>
      arabicBody ?? paragraphsOf(arabic).map(arabicSafe).join('\n\n');

  String get originalText => originalBody ?? paragraphsOf(original).join('\n\n');

  /// سطر اللغة: «إنجليزي ← عربي» لما تكون مترجمة، وإلا «عربي (أصلي)».
  String get languagePair {
    final target = translated ? 'عربي' : '';
    final source = originalLabel.isEmpty ? '' : originalLabel;
    if (target.isEmpty) {
      return source.isEmpty ? '' : '$source (أصلي)';
    }
    if (source.isEmpty) return target;
    // فاصل من غير أي حرف مش في الخط المرفق: الشرطة موجودة، والسهم لأ.
    return '$source - $target';
  }

  /// سطور الترويسة اللي بتتكتب في الملف وبتتقري منه تاني.
  List<String> get headerLines {
    final out = <String>[];
    if (platform.trim().isNotEmpty) out.add('المنصة: ${platform.trim()}');
    if (durationSeconds > 0) {
      final m = durationSeconds ~/ 60;
      final s = (durationSeconds % 60).toString().padLeft(2, '0');
      out.add('المدة: $m:$s');
    }
    final pair = languagePair;
    if (pair.isNotEmpty) out.add('اللغة: $pair');
    final at = savedAt ?? DateTime.now();
    out.add(
      'التاريخ: ${at.year.toString().padLeft(4, '0')}-'
      '${at.month.toString().padLeft(2, '0')}-'
      '${at.day.toString().padLeft(2, '0')}',
    );
    return out;
  }

  bool get hasArabic => arabicText.trim().isNotEmpty;

  bool get hasOriginal => originalText.trim().isNotEmpty;

  /// الملف كامل: العنوان، وبعدين قسم لكل نص، مفصولين بخط.
  ///
  /// القسمين منفصلين تمامًا، مش متشابكين: عربي الأول وبعده الأصلي، ولو
  /// مفيش ترجمة يبقى قسم واحد بس من غير تكرار.
  String get fileText {
    final buffer = StringBuffer();
    final cleanTitle = title.trim();
    if (cleanTitle.isNotEmpty) {
      buffer.writeln(cleanTitle);
      buffer.writeln('=' * 24);
    }
    // ترويسة واحدة مفهومة: المنصة، المدة، اللغة، تاريخ الحفظ. قبل كده
    // الملف كان عنوان وخط وخلاص، واللي يفتحه بعد شهر مش عارف هو منين.
    for (final line in headerLines) {
      buffer.writeln(line);
    }
    if (cleanTitle.isNotEmpty || headerLines.isNotEmpty) buffer.writeln();

    if (hasArabic) {
      buffer.writeln('الترجمة العربية');
      buffer.writeln('-' * 24);
      buffer.writeln();
      buffer.writeln(arabicText);
      buffer.writeln();
    }
    if (hasOriginal && (!hasArabic || originalText.trim() != arabicText.trim())) {
      final label = originalLabel.isEmpty ? 'النص الأصلي' : 'النص الأصلي ($originalLabel)';
      buffer.writeln(label);
      buffer.writeln('-' * 24);
      buffer.writeln();
      buffer.writeln(originalText);
    }
    return buffer.toString().trimRight() + '\n';
  }
}

/// السطور بتتحوّل لفقرات: سكوت ثانيتين أو ٣ جمل كاملة = فقرة جديدة.
List<String> paragraphsOf(List<Cue> cues) {
  final out = <String>[];
  final buffer = StringBuffer();
  var sentences = 0;
  var words = 0;
  Duration? previousEnd;

  void flush() {
    final text = buffer.toString().trim();
    if (text.isNotEmpty) out.add(text);
    buffer.clear();
    sentences = 0;
    words = 0;
  }

  for (final cue in cues) {
    // السطر بيتنضف من أي سطر جديد جواه: كابشن يوتيوب التلقائي بيجيب
    // نص مقطوع في نص الجملة، ولو سيبنا السطر الجديد الفقرة بتتقري مقطوعة.
    final text = _clean(cue.text);
    if (text.isEmpty) continue;
    final gap = previousEnd == null
        ? Duration.zero
        : cue.start - previousEnd;
    // سكوت ثانيتين = فقرة جديدة (نفس قاعدة P5).
    if (gap >= const Duration(seconds: 2)) flush();
    final cueWords = _wordCount(text);
    // السقف بيتحسب **قبل** الإضافة: لو السطر الجديد هيعدّي ٦٠ كلمة،
    // الفقرة بتتقفل الأول. من غير كده سطر طويل كان بيوصل لـ٨٠.
    if (words > 0 && words + cueWords > maxParagraphWords) flush();
    if (buffer.isNotEmpty) buffer.write(' ');
    buffer.write(text);
    sentences += _sentenceCount(text);
    words += cueWords;
    previousEnd = cue.end;
    // السقف: ٣ جمل أو ٦٠ كلمة، أيهما أول. من غير السقف ده الكابشن
    // المصري اللي بلا نقط بيطلع حيطة نص واحدة.
    if (sentences >= 3 || words >= maxParagraphWords) flush();
  }
  flush();
  return out;
}

/// أقصى عدد كلمات في فقرة واحدة. السقف ده مقصود: كابشن تلقائي بلا ترقيم
/// بيكبر لحد ما الفقرة تبقى صفحة.
const int maxParagraphWords = 60;

int _wordCount(String text) =>
    text.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).length;

/// علامة RTL قبل الفقرة اللي بتبدأ بحاجة محايدة (رقم أو ترقيم أو لاتيني).
///
/// القاعدة: العلامة بتتحط **بس** لما تكون محتاجة. فقرة عربية بتبدأ بحرف
/// عربي مش محتاجة أي علامة، والملف بيفضل نظيف في البحث والنسخ.
String arabicSafe(String paragraph) {
  final text = paragraph.trim();
  if (text.isEmpty) return text;
  final first = text.runes.first;
  final isArabic =
      (first >= 0x0600 && first <= 0x06FF) ||
      (first >= 0x0750 && first <= 0x077F) ||
      (first >= 0xFB50 && first <= 0xFDFF) ||
      (first >= 0xFE70 && first <= 0xFEFF);
  return isArabic ? text : '\u200F$text';
}

/// تنضيف سطر واحد: سطر جديد = مسافة، ومسافات مكررة بتتقفل.
String _clean(String raw) {
  return raw
      .replaceAll('\r', ' ')
      .replaceAll('\n', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

/// عدد الجمل الكاملة في سطر: نقاط واستفهام وتعجب، عربي وإنجليزي.
int _sentenceCount(String text) {
  return RegExp(r'[.!?؟…]+').allMatches(text).length;
}

/// اسم الملف: عنوان الفيديو منظّف من أي حاجة مش صالحة لاسم ملف.
String transcriptFileName(String title) {
  final cleaned = title
      .replaceAll(RegExp(r'[\\/:*?"<>|]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final base = cleaned.isEmpty ? 'safi-transcript' : cleaned;
  final capped = base.length > 80 ? base.substring(0, 80).trim() : base;
  return '$capped.txt';
}

/// اسم المنصة بالعربي من الرابط: «يوتيوب»، «فيسبوك»، «تيك توك»…
String platformLabelFor(String url) {
  final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
  if (host.isEmpty) return '';
  if (host.contains('youtu')) return 'يوتيوب';
  if (host.contains('facebook') || host.contains('fb.watch')) return 'فيسبوك';
  if (host.contains('tiktok')) return 'تيك توك';
  if (host.contains('instagram')) return 'إنستجرام';
  if (host.contains('twitter') || host == 'x.com') return 'إكس';
  if (host.contains('vimeo')) return 'فيميو';
  if (host.contains('dailymotion')) return 'ديلي موشن';
  return host.replaceFirst('www.', '');
}

/// اسم اللغة بالعربي من كودها: السطر في الشيت والملف بيقول «إنجليزي»
/// مش «en».
String languageLabelFor(String code) {
  final key = code.trim().toLowerCase();
  const names = <String, String>{
    'ar': 'عربي',
    'en': 'إنجليزي',
    'fr': 'فرنسي',
    'de': 'ألماني',
    'es': 'إسباني',
    'it': 'إيطالي',
    'pt': 'برتغالي',
    'tr': 'تركي',
    'ru': 'روسي',
    'hi': 'هندي',
    'ur': 'أردي',
    'id': 'إندونيسي',
    'fa': 'فارسي',
    'ja': 'ياباني',
    'ko': 'كوري',
    'zh': 'صيني',
    'nl': 'هولندي',
    'pl': 'بولندي',
    'sv': 'سويدي',
    'uk': 'أوكراني',
  };
  return names[key] ?? (key.isEmpty ? 'النص الأصلي' : key);
}

/// قراءة ملف `.txt` اللي كتبناه رجوع لقسمين.
///
/// المصدر واحد للقارئ وللملف، فالقارئ مابيبقاش معتمد على ملف الترجمة
/// الجانبي: بيقرا المستند اللي فيه القسمين، ولو المستند مش موجود بيرجع
/// للسطور.
Transcript transcriptFromFileText(String raw, {String title = ''}) {
  final lines = raw.replaceAll('\r\n', '\n').split('\n');
  String? arabicBody;
  String? originalBody;
  var originalLabel = '';
  String? current;
  final buffer = StringBuffer();

  void flush() {
    final text = buffer.toString().trim();
    buffer.clear();
    if (text.isEmpty) return;
    if (current == 'arabic') {
      arabicBody = text;
    } else if (current == 'original') {
      originalBody = text;
    }
  }

  var head = <String>[];
  var platform = '';
  var durationSeconds = 0;
  String? pair;
  DateTime? savedAt;
  for (final line in lines) {
    final trimmed = line.trim();
    // ترويسة الملف: بتتقري عشان القارئ يعرض نفس اللي في الملف.
    if (trimmed.startsWith('المنصة:')) {
      platform = trimmed.substring('المنصة:'.length).trim();
      continue;
    }
    if (trimmed.startsWith('المدة:')) {
      final parts = trimmed.substring('المدة:'.length).trim().split(':');
      if (parts.length == 2) {
        final m = int.tryParse(parts[0].trim()) ?? 0;
        final sec = int.tryParse(parts[1].trim()) ?? 0;
        durationSeconds = m * 60 + sec;
      }
      continue;
    }
    if (trimmed.startsWith('اللغة:')) {
      pair = trimmed.substring('اللغة:'.length).trim();
      continue;
    }
    if (trimmed.startsWith('التاريخ:')) {
      savedAt = DateTime.tryParse(trimmed.substring('التاريخ:'.length).trim());
      continue;
    }
    if (trimmed == 'الترجمة العربية') {
      if (current == null) head = buffer.toString().trim().split('\n');
      flush();
      current = 'arabic';
      continue;
    }
    if (trimmed.startsWith('النص الأصلي')) {
      if (current == null) head = buffer.toString().trim().split('\n');
      flush();
      current = 'original';
      final open = trimmed.indexOf('(');
      final close = trimmed.indexOf(')');
      if (open >= 0 && close > open) {
        originalLabel = trimmed.substring(open + 1, close).trim();
      }
      continue;
    }
    // خطوط القواعد الفاصلة مالهاش معنى في القراءة.
    if (RegExp(r'^[-=]{3,}$').hasMatch(trimmed)) continue;
    if (current == null) {
      buffer.writeln(line);
    } else {
      buffer.writeln(line);
    }
  }
  flush();

  final cleanedTitle = title.isNotEmpty
      ? title
      : (head.isNotEmpty ? head.firstWhere((l) => l.trim().isNotEmpty, orElse: () => '') : '');
  // «إنجليزي ← عربي» راجعة للغة الأصل والاتجاه.
  var translated = arabicBody != null;
  // الملفات القديمة كتبت الفاصل سهم، والجديدة شرطة: بنقرا الاتنين.
  if (pair != null && (pair.contains(' - ') || pair.contains('←'))) {
    final parts = pair.split(RegExp(r'\s*[-←]\s*'));
    if (parts.length == 2) {
      final source = parts[0].trim();
      if (originalLabel.isEmpty && source.isNotEmpty) originalLabel = source;
      translated = true;
    }
  } else if (pair != null && pair.contains('(أصلي)')) {
    translated = false;
    if (originalLabel.isEmpty) {
      originalLabel = pair.replaceAll('(أصلي)', '').trim();
    }
  }
  return Transcript(
    title: cleanedTitle.trim(),
    originalLabel: originalLabel,
    arabicBody: arabicBody,
    originalBody: originalBody,
    platform: platform,
    durationSeconds: durationSeconds,
    savedAt: savedAt,
    translated: translated,
  );
}

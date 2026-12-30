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
  });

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

  String get arabicText => arabicBody ?? paragraphsOf(arabic).join('\n\n');

  String get originalText => originalBody ?? paragraphsOf(original).join('\n\n');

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
      buffer.writeln();
    }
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
  Duration? previousEnd;

  void flush() {
    final text = buffer.toString().trim();
    if (text.isNotEmpty) out.add(text);
    buffer.clear();
    sentences = 0;
  }

  for (final cue in cues) {
    final text = _clean(cue.text);
    if (text.isEmpty) continue;
    final gap = previousEnd == null
        ? Duration.zero
        : cue.start - previousEnd;
    if (gap >= const Duration(seconds: 2)) flush();
    if (buffer.isNotEmpty) buffer.write(' ');
    buffer.write(text);
    sentences += _sentenceCount(text);
    previousEnd = cue.end;
    if (sentences >= 3) flush();
  }
  flush();
  return out;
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
  for (final line in lines) {
    final trimmed = line.trim();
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
  return Transcript(
    title: cleanedTitle.trim(),
    originalLabel: originalLabel,
    arabicBody: arabicBody,
    originalBody: originalBody,
  );
}

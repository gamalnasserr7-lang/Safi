/// تاب «نص فقط»: النص من غير أي ميديا.
///
/// القرارات كلها هنا (المحتوى، الترتيب، التوقيت، الاسم، رسالة «مفيش نص»)،
/// والواجهة بتستخدمها. مفيش ffmpeg ومفيش ستريم ميديا في المسار ده.
library;

import 'package:flutter/foundation.dart';

import 'subtitles.dart';
import 'transcript.dart';

/// وجهة النص الافتراضية، مستقلة تمامًا عن مسار الفيديو.
const String defaultTextFolder = 'Documents/Safi/الترجمات';

/// رسالة «مفيش نص» لفيديو يوتيوب مالوش ترجمة أصلًا.
const String noCaptionsMessage = 'الفيديو ده مفيش ليه نص أو ترجمة متاحة من المصدر';

/// رسالة مختلفة تمامًا لرابط من منصة مفيش لها محرك نص عندنا (فيسبوك،
/// تيك توك…). الرسالة الأولى لو اتقالت هنا هتتقري كعيب في التطبيق، وهي
/// حد معروف.
const String noCaptionEngineMessage =
    'استخراج النص متاح لفيديوهات يوتيوب بس دلوقتي';

/// منصة ليها محرك نص؟ يوتيوب بس (timedtext أو yt-dlp).
bool hasCaptionEngine(String url) {
  final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
  if (host.isEmpty) return false;
  return host == 'youtu.be' ||
      host.endsWith('youtube.com') ||
      host.endsWith('youtube-nocookie.com') ||
      host.endsWith('m.youtube.com');
}

/// الرسالة الصح حسب المصدر: حد معروف، ولا مفيش ترجمة على الفيديو.
String noTextMessageFor(String url) =>
    hasCaptionEngine(url) ? noCaptionsMessage : noCaptionEngineMessage;

/// إيه اللي بيتكتب في الملف.
enum TextOutput { original, arabic, both }

extension TextOutputLabel on TextOutput {
  String get label => switch (this) {
        TextOutput.original => 'النص الأصلي فقط',
        TextOutput.arabic => 'الترجمة العربية فقط',
        TextOutput.both => 'الاتنين - العربي الأول',
      };
}

/// توقيت بالدقايق والثواني بأرقام لاتينية (نفس قرار التوقيتات في التطبيق).
String cueStamp(Duration at) {
  final total = at.inSeconds < 0 ? 0 : at.inSeconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final s = total % 60;
  final mm = m.toString().padLeft(2, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

/// بيقصّ الكيوات على مدى زمني: اللي برّه بيتشال، واللي على الحد بيتربّط
/// بيه، والتوقيت بيبدأ من صفر في الناتج.
///
/// من غير الإعادة للصفر، الملف اللي بيقول «الجزء من ٥:٠٠» هيبدأ بطوابع
/// ٥:٠٠ وده مش اللي المستخدم طلبه.
List<Cue> clipCues(List<Cue> cues, {int? start, int? end}) {
  if (start == null && end == null) return cues;
  final from = start ?? 0;
  final to = end ?? (1 << 40);
  if (to <= from) return const <Cue>[];
  final out = <Cue>[];
  for (final cue in cues) {
    final cueStart = cue.start.inMilliseconds / 1000.0;
    final cueEnd = cue.end.inMilliseconds / 1000.0;
    if (cueEnd <= from || cueStart >= to) continue;
    final s = cueStart < from ? from : cueStart;
    final e = cueEnd > to ? to : cueEnd;
    out.add(
      Cue(
        start: Duration(milliseconds: ((s - from) * 1000).round()),
        end: Duration(milliseconds: ((e - from) * 1000).round()),
        text: cue.text,
      ),
    );
  }
  return out;
}

/// جسم النص: فقرات عادية، أو سطر لكل جملة بتوقيته لو المفتاح مفتوح.
String textOnlyBody(List<Cue> cues, {bool includeTimestamps = false}) {
  if (cues.isEmpty) return '';
  if (!includeTimestamps) {
    return paragraphsOf(cues).map(arabicSafe).join('\n\n');
  }
  final lines = <String>[];
  for (final cue in cues) {
    final text = cue.text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (text.isEmpty) continue;
    lines.add('[${cueStamp(cue.start)}] $text');
  }
  return lines.join('\n');
}

/// الملف كامل: ترويسة P5 نفسه، والأقسام حسب الوجهة المختارة.
///
/// العربي الأول دايمًا لما يكون فيه اتنين، وبفاصل نضيف — مش متشابكين.
String buildTextOnlyText({
  required String title,
  required List<Cue> arabic,
  required List<Cue> original,
  required String originalLabel,
  required TextOutput output,
  bool includeTimestamps = false,
  String platform = '',
  int durationSeconds = 0,
  DateTime? savedAt,
}) {
  final arabicBody = textOnlyBody(arabic, includeTimestamps: includeTimestamps);
  final originalBody =
      textOnlyBody(original, includeTimestamps: includeTimestamps);
  final wantsArabic = output != TextOutput.original;
  final wantsOriginal = output != TextOutput.arabic;
  final hasArabic = wantsArabic && arabicBody.trim().isNotEmpty;
  final hasOriginal = wantsOriginal && originalBody.trim().isNotEmpty;
  if (!hasArabic && !hasOriginal) return '';

  return Transcript(
    title: title,
    arabic: const <Cue>[],
    original: const <Cue>[],
    originalLabel: originalLabel,
    arabicBody: hasArabic ? arabicBody : null,
    originalBody: hasOriginal ? originalBody : null,
    platform: platform,
    durationSeconds: durationSeconds,
    savedAt: savedAt,
    translated: hasArabic && output == TextOutput.both,
  ).fileText;
}

/// اسم الملف: نفس منظّف P5، فمفيش اسمين لنفس الفيديو.
String textOnlyFileName(String title) => transcriptFileName(title);

/// حجم الملف بالكيلوبايت للكارت: أقل من كيلو بيتقال بالبايت.
String textOnlySizeLabel(int bytes) {
  if (bytes <= 0) return '-';
  if (bytes < 1024) return '$bytes بايت';
  final kb = (bytes / 1024);
  return kb >= 10 ? '${kb.round()} كيلوبايت' : '${kb.toStringAsFixed(1)} كيلوبايت';
}

/// وسم اللغة اللي بيتعرض على كارت «نص فقط».
String textOnlyLanguageTag({
  required TextOutput output,
  required String originalLabel,
}) {
  return switch (output) {
    TextOutput.arabic => 'عربي',
    TextOutput.original => originalLabel.isEmpty ? 'أصلي' : originalLabel,
    TextOutput.both =>
      originalLabel.isEmpty ? 'عربي + أصلي' : 'عربي + $originalLabel',
  };
}

/// صلاحية الوجهة اترفعت؟ الرسالة العربية الواضحة، بلا fallback صامت.
const String textFolderRevokedMessage =
    'مجلد النص مش متاح دلوقتي. اختار مجلد تاني من «تغيير المجلد».';

/// إعدادات تاب «نص فقط» المحفوظة (مستقلة عن مسار الفيديو).
@immutable
class TextOnlySettings {
  const TextOnlySettings({
    this.output = TextOutput.both,
    this.includeTimestamps = false,
    this.folder = defaultTextFolder,
    this.rangeStart,
    this.rangeEnd,
  });

  final TextOutput output;
  final bool includeTimestamps;

  /// مدى زمني بالثواني: النص بيطلع للجزء ده بس، ومبدوء من صفر.
  /// الاتنين null معناها النص كله.
  final int? rangeStart;
  final int? rangeEnd;

  bool get hasRange =>
      rangeStart != null && rangeEnd != null && rangeEnd! > rangeStart!;

  /// مجلد النص: الافتراضي Documents/Safi/الترجمات، أو SAF URI اختاره المستخدم.
  final String folder;

  bool get isDefaultFolder => folder == defaultTextFolder;

  TextOnlySettings copyWith({
    TextOutput? output,
    bool? includeTimestamps,
    String? folder,
    int? rangeStart,
    int? rangeEnd,
  }) =>
      TextOnlySettings(
        output: output ?? this.output,
        includeTimestamps: includeTimestamps ?? this.includeTimestamps,
        folder: folder ?? this.folder,
        rangeStart: rangeStart,
        rangeEnd: rangeEnd,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'output': output.name,
        'timestamps': includeTimestamps,
        'folder': folder,
        'rangeStart': rangeStart,
        'rangeEnd': rangeEnd,
      };

  factory TextOnlySettings.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const TextOnlySettings();
    final name = raw['output'];
    final output = TextOutput.values.firstWhere(
      (value) => value.name == name,
      orElse: () => TextOutput.both,
    );
    final folder = raw['folder'];
    final start = raw['rangeStart'];
    final end = raw['rangeEnd'];
    return TextOnlySettings(
      rangeStart: start is num && start > 0 ? start.toInt() : null,
      rangeEnd: end is num && end > 0 ? end.toInt() : null,
      output: output,
      includeTimestamps: raw['timestamps'] is bool ? raw['timestamps'] as bool : false,
      folder: folder is String && folder.trim().isNotEmpty
          ? folder
          : defaultTextFolder,
    );
  }
}

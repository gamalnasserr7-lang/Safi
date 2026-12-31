import '../models/models.dart';
import 'subtitles.dart';

/// قراءة وقت بصيغة `mm:ss` أو `h:mm:ss`. بترجّع الثواني، أو null لو الشكل
/// غلط. الدقائق والثواني لازم يكونوا أقل من ٦٠، والساعات أقل من ٢٤.
int? parseMmSs(String raw) {
  var text = raw.trim();
  if (text.isEmpty) return null;
  // الفاصلة العشرية بلغتنا بتتكتب «٫» أو «,» أو «.»، وكلهم بيتقروا هنا.
  text = text.replaceAll('\u066B', '.').replaceAll(',', '.').replaceAll('\u060C', '.');

  // رقم لوحده = ثواني. «80» يعني دقيقة وعشرين.
  if (RegExp(r'^[0-9]+$').hasMatch(text)) {
    final seconds = int.tryParse(text);
    if (seconds == null || seconds > 86399) return null;
    return seconds;
  }

  // نقطة واحدة = دقايق.ثواني: «1.20» يعني دقيقة وعشرين.
  final dotted = text.split('.');
  if (dotted.length == 2) {
    if (dotted.any((part) => part.isEmpty || part.length > 3)) return null;
    if (!RegExp(r'^[0-9]+$').hasMatch(dotted[0]) || !RegExp(r'^[0-9]+$').hasMatch(dotted[1])) {
      return null;
    }
    final minutes = int.parse(dotted[0]);
    final seconds = int.parse(dotted[1]);
    if (seconds > 59) return null;
    return minutes * 60 + seconds;
  }

  final parts = text.split(':');
  if (parts.length < 2 || parts.length > 3) return null;
  final numbers = <int>[];
  for (final part in parts) {
    if (part.isEmpty || part.length > 3 || !RegExp(r'^[0-9]+$').hasMatch(part)) return null;
    numbers.add(int.parse(part));
  }
  final int hours;
  final int minutes;
  final int seconds;
  if (numbers.length == 3) {
    hours = numbers[0];
    minutes = numbers[1];
    seconds = numbers[2];
    if (hours > 23) return null;
  } else {
    hours = 0;
    minutes = numbers[0];
    seconds = numbers[1];
  }
  if (minutes > 59 || seconds > 59) return null;
  return hours * 3600 + minutes * 60 + seconds;
}

/// الشكل اللي بيتعرض للمستخدم: `1:20` أو `1:02:05`.
String formatTrimInput(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return h > 0 ? '$h:${two(m)}:${two(s)}' : '$m:${two(s)}';
}

/// صيغة yt-dlp للمقطع: HH:MM:SS.
String formatSectionTime(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(s)}';
}

/// حدود المقطع كعلامة داخلية للتطبيق، مش فلاج للمحرك.
///
/// **السبب:** المحرك لما بيقص بـ`--download-sections` بيرجّع شريحة مبدوءة
/// من الصفر، فلو حصل أي إزاحة (بيبدأ من keyframe قبل الطلب) الشريحة نفسها
/// مابتبقاش من 00:00 الحقيقي، وأي قص محلي بعدها بيقص حتة تانية خالص.
/// دلوقتي التنزيل دايمًا كامل، والقص بيحصل محليًا مرة واحدة على ملف
/// الـ00:00 بتاعه هو. العلامة دي هي اللي بتوصّل الحدود للطابور.
const String trimMarkerKey = '--safi-trim';

List<DownloadOption> trimOptions(int fromSeconds, int toSeconds) {
  if (toSeconds <= fromSeconds) return const <DownloadOption>[];
  return <DownloadOption>[
    DownloadOption(trimMarkerKey, '*${formatSectionTime(fromSeconds)}-${formatSectionTime(toSeconds)}'),
  ];
}

/// فلاجز الترجمة للمحرك: هو اللي ينزّل ملف الترجمة مع الفيديو بنفسه.
///
/// قبل كده كان التطبيق بيجيب رابط الترجمة بنفسه على HTTP، وده كان بيقع في
/// حاجات كتير: كوكيز، هيدرز، تحويلات، وردود فاضية. المحرك بيعرف يعملها صح،
/// فبقى هو المسؤول، والتطبيق بيلاقي الملف اللي كتبه.
///
/// اللغة المطلوبة هي **اللي المستخدم شافها**، مش لغة المصدر: لما التركة
/// مترجمة، المحرك بيتسأل عن لغة الترجمة (`translateTo`). لو بعتنا كود المصدر
/// مع تركة مترجمة، المحرك بينزّل الفيديو بلغته الأصلية والواجهة بتقول حاجة
/// تانية — وده كان بيخلي الترجمة «مش مظبوطة».
///
/// والصيغة srt مش vtt: أغلب المشغلات على أندرويد بتقرا `.srt` جنب الفيديو
/// لوحدها، والـvtt بتتجاهله.
List<DownloadOption> subtitleOptions(SubtitleTrack track) {
  final wanted = (track.translateTo ?? '').trim().isNotEmpty
      ? track.translateTo!.trim()
      : track.code;
  return <DownloadOption>[
    const DownloadOption('--write-subs'),
    const DownloadOption('--write-auto-subs'),
    DownloadOption(
      '--sub-langs',
      // الكود بالظبط زي ما المستخدم شافه. النمط الواسع ar.* كان بيمسك كل
      // الترجمات المترجمة آليًا (ar-en-GB وأخواتها)، ويوتيوب بيرد 429 على
      // الجلب ده وبيوقف التنزيل كله.
      wanted,
    ),
    const DownloadOption('--convert-subs', 'srt'),
    const DownloadOption('--sub-format', 'srt/best'),
  ];
}

/// حدود المقطع من فلاجز المحرك: `*HH:MM:SS-HH:MM:SS`.
///
/// الشيت بيحوّل الحقلين لفلاجز، والطابور بيعيد بناء العنصر من الحفظ. القراءة
/// من الفلاجز نفسها بتخلي الحدود تعيش مع العنصر من غير عقد تاني بين الشيت
/// والطابور.
({int start, int end})? parseTrimSection(List<DownloadOption> extras) {
  for (final option in extras) {
    // العلامة الداخلية، وبرضه الصيغة القديمة المحفوظة في عناصر قديمة:
    // العنصر القديم بيتنزّل كامل ويتقص محليًا، وده الصح.
    if (option.key != trimMarkerKey && option.key != '--download-sections') {
      continue;
    }
    final value = option.value ?? '';
    final match = RegExp(r'^\*([0-9:]+)-([0-9:]+)$').firstMatch(value.trim());
    if (match == null) continue;
    final start = parseMmSs(match.group(1)!);
    final end = parseMmSs(match.group(2)!);
    if (start == null || end == null || end <= start) continue;
    return (start: start, end: end);
  }
  return null;
}

/// سبب رفض المقطع بالعربي، أو null لو سليم. الحقلين فاضيين معناه «الفيديو
/// كله» ومش خطأ.
String? trimProblem(String from, String to, {int? durationSeconds}) {
  final fromText = from.trim();
  final toText = to.trim();
  if (fromText.isEmpty && toText.isEmpty) return null;
  if (fromText.isEmpty || toText.isEmpty) return 'اكتب البداية والنهاية الاتنين، أو سيبهم فاضيين.';
  final start = parseMmSs(fromText);
  final end = parseMmSs(toText);
  if (start == null || end == null) return 'الصيغة مش مفهومة، اكتب زي 1:20 أو 80 (ثواني).';
  if (end <= start) return 'النهاية لازم تكون بعد البداية.';
  if (durationSeconds != null && durationSeconds > 0) {
    if (start >= durationSeconds) return 'البداية بعد آخر الفيديو.';
    if (end > durationSeconds + 5) return 'النهاية بعد آخر الفيديو.';
  }
  return null;
}


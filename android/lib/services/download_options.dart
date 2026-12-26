import '../models/models.dart';

/// اختيار الترجمة في شيت الجودة.
enum SubtitleChoice { none, arabic, english, auto }

extension SubtitleChoiceText on SubtitleChoice {
  String get label => switch (this) {
        SubtitleChoice.none => 'بدون',
        SubtitleChoice.arabic => 'عربي',
        SubtitleChoice.english => 'إنجليزي',
        SubtitleChoice.auto => 'تلقائي',
      };
}

/// الفلاجز اللي بتتضاف لتنزيل الترجمة.
///
/// `--write-subs` للترجمات المنشورة، و`--write-auto-subs` للترجمة التلقائية،
/// و`--sub-langs` بيحدد اللغات، و`--embed-subs` بيثبّتها جوّه الفيديو
/// بـffmpeg اللي جوّه التطبيق بدل ما تسيب ملف منفصل.
List<DownloadOption> subtitleOptions(SubtitleChoice choice, {bool embed = false}) {
  if (choice == SubtitleChoice.none) return const <DownloadOption>[];
  final langs = switch (choice) {
    SubtitleChoice.arabic => 'ar.*',
    SubtitleChoice.english => 'en.*',
    SubtitleChoice.auto => 'ar.*,en.*',
    SubtitleChoice.none => '',
  };
  return <DownloadOption>[
    const DownloadOption('--write-subs'),
    const DownloadOption('--write-auto-subs'),
    DownloadOption('--sub-langs', langs),
    if (embed) const DownloadOption('--embed-subs'),
  ];
}

/// قراءة وقت بصيغة `mm:ss` أو `h:mm:ss`. بترجّع الثواني، أو null لو الشكل
/// غلط. الدقائق والثواني لازم يكونوا أقل من ٦٠، والساعات أقل من ٢٤.
int? parseMmSs(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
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

/// صيغة yt-dlp للمقطع: HH:MM:SS.
String formatSectionTime(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  final h = safe ~/ 3600;
  final m = (safe % 3600) ~/ 60;
  final s = safe % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  return '${two(h)}:${two(m)}:${two(s)}';
}

/// فلاجز المقطع المحدد: `--download-sections "*start-end"` مع
/// `--force-keyframes-at-cuts` عشان القص يبقى على keyframe نضيف.
List<DownloadOption> trimOptions(int fromSeconds, int toSeconds) {
  if (toSeconds <= fromSeconds) return const <DownloadOption>[];
  return <DownloadOption>[
    DownloadOption('--download-sections', '*${formatSectionTime(fromSeconds)}-${formatSectionTime(toSeconds)}'),
    const DownloadOption('--force-keyframes-at-cuts'),
  ];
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
  if (start == null || end == null) return 'الصيغة mm:ss، مثال 01:30.';
  if (end <= start) return 'النهاية لازم تكون بعد البداية.';
  if (durationSeconds != null && durationSeconds > 0) {
    if (start >= durationSeconds) return 'البداية بعد آخر الفيديو.';
    if (end > durationSeconds + 5) return 'النهاية بعد آخر الفيديو.';
  }
  return null;
}

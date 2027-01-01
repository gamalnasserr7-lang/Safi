String formatBytes(int? bytes) {
  if (bytes == null || bytes <= 0) return '-';
  const units = ['بايت', 'ك.ب', 'م.ب', 'ج.ب'];
  var value = bytes.toDouble();
  var unit = 0;
  while (value >= 1024 && unit < units.length - 1) {
    value /= 1024;
    unit++;
  }
  final digits = value >= 100 || unit == 0 ? 0 : 1;
  return '${value.toStringAsFixed(digits)} ${units[unit]}';
}

String formatDuration(int seconds) {
  if (seconds <= 0) return '';
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  final mm = m.toString().padLeft(h > 0 ? 2 : 1, '0');
  final ss = s.toString().padLeft(2, '0');
  return h > 0 ? '$h:$mm:$ss' : '$mm:$ss';
}

String formatSpeed(double? bytesPerSecond) {
  if (bytesPerSecond == null || bytesPerSecond <= 0) return '-';
  return '${formatBytes(bytesPerSecond.round())}/ث';
}

String formatEta(int? seconds) {
  if (seconds == null || seconds <= 0) return '-';
  if (seconds < 60) return 'باقي $seconds ث';
  final m = seconds ~/ 60;
  final s = seconds % 60;
  return 'باقي $m د $s ث';
}

String shortenFolder(String path) {
  if (path.length <= 22) return path;
  final parts = path.split('/').where((p) => p.isNotEmpty).toList();
  if (parts.length < 2) return path;
  return '…/${parts[parts.length - 1]}';
}

/// جودة التنزيل في جملة واحدة تتحط على الصف بعد ما يخلص:
/// «نزل بجودة 1080p» للفيديو، و«نزل صوت 128kbps» للصوت.
///
/// بترجّع null لو مفيش أي معلومة جودة (سجل قديم من غير حقول)، عشان الصف
/// مايقولش حاجة مش عارفها.
String? downloadedQualityLine({
  required bool isAudio,
  int? height,
  String? label,
  String? audioQuality,
}) {
  final raw = (label ?? '').trim();
  // اللابل في التطبيق زي «1080p · MP4» أو «128kbps · صوت».
  final first = raw.isEmpty ? '' : raw.split('·').first.trim();
  if (isAudio) {
    final quality = (audioQuality ?? '').trim().isNotEmpty ? audioQuality!.trim() : first;
    if (quality.isEmpty) return 'نزل صوت';
    return 'نزل صوت $quality';
  }
  final pixels = height;
  if (pixels != null && pixels > 0) return 'نزل بجودة ${pixels}p';
  if (first.isEmpty) return null;
  return 'نزل بجودة $first';
}

/// اسم ملف الترجمة اللي بيتحط جنب الفيديو: `<اسم الفيديو>.<اللغة>.srt`.
///
/// srt مش vtt: مشغّلات أندرويد بتلاقي srt جنب الفيديو وتحمّله لوحدها،
/// وبتتجاهل vtt في أغلب الأجهزة.
///
/// الاسم بيتنضّف من أي حرف يقدر يخرج الملف بره المجلد، واللغة بتتنضّف لنفس
/// السبب. الاسم الطويل بيتقصّ عشان المسار الكامل يفضل معقول.
/// لغة ملف الترجمة من اسمه: v.en.srt -> إنجليزي.
///
/// الاسم بيتكتب باللغة اللي اتجابت فعلًا، فالاسم هو الدليل اللي الشاشة
/// بتقوله للمستخدم. ترجمة إنجليزي مكتوب عليها «عربي» أسوأ من مفيش ترجمة.
String subtitleLanguageLabel(String? path) {
  if (path == null || path.trim().isEmpty) return '';
  final name = path.split('/').last;
  final match =
      RegExp(r'\.([a-z]{2,3})(?:-[A-Za-z]{2,4})?\.(?:srt|vtt)$').firstMatch(name);
  final code = (match?.group(1) ?? '').toLowerCase();
  return switch (code) {
    'ar' => 'عربي',
    'en' => 'إنجليزي',
    'fr' => 'فرنسي',
    'de' => 'ألماني',
    'es' => 'إسباني',
    'tr' => 'تركي',
    'ru' => 'روسي',
    'hi' => 'هندي',
    'ur' => 'أردي',
    'id' => 'إندونيسي',
    _ => code,
  };
}

String subtitleFileName(String title, String code) {
  final cleaned = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\u0000-\u001F]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final stem = cleaned.isEmpty
      ? 'safi'
      : (cleaned.length > 80 ? cleaned.substring(0, 80).trim() : cleaned);
  // اللغة بتتنضّف للأساس بس: الكود بييجي أحيانًا مركّب زي ar_AR أو pt-BR،
  // وكان بيطلع في اسم الملف «ar_ar» و«pt_br» — كود مش لغة.
  final base = code.toLowerCase().split(RegExp(r'[-_]')).first;
  final lang = base.replaceAll(RegExp(r'[^a-z0-9]'), '');
  return lang.isEmpty ? '$stem.srt' : '$stem.$lang.srt';
}


/// فكّ كيانات HTML اللي بتيجي من كشط الصفحات: &#x7; و&#39; و&amp;quot;.
///
/// العنوان بيتبني من صفحة فيها كيانات متشفّرة مرتين، وكان بيوصل للمستخدم
/// كده: "146K views &amp;#x7; 3.4K reactio…". بيتفكّ مرة ومرتين لحد ما
/// يبقى نص عادي، وقبل ما يبقى اسم ملف كمان.
String decodeHtmlEntities(String input) {
  var text = input;
  for (var pass = 0; pass < 3; pass++) {
    final next = _decodeOnce(text);
    if (next == text) break;
    text = next;
  }
  return text;
}

String _decodeOnce(String input) {
  var text = input;
  text = text.replaceAllMapped(
    RegExp(r'&#x([0-9a-fA-F]{1,6});'),
    (match) {
      final code = int.tryParse(match.group(1)!, radix: 16);
      if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
      return String.fromCharCode(code);
    },
  );
  text = text.replaceAllMapped(
    RegExp(r'&#([0-9]{1,7});'),
    (match) {
      final code = int.tryParse(match.group(1)!);
      if (code == null || code <= 0 || code > 0x10FFFF) return match.group(0)!;
      return String.fromCharCode(code);
    },
  );
  const named = <String, String>{
    '&amp;': '&',
    '&quot;': '"',
    '&#39;': "'",
    '&apos;': "'",
    '&lt;': '<',
    '&gt;': '>',
    '&nbsp;': ' ',
    '&hellip;': '…',
    '&mdash;': '-',
    '&ndash;': '–',
    '&rsquo;': '’',
    '&lsquo;': '‘',
    '&ldquo;': '“',
    '&rdquo;': '”',
  };
  named.forEach((entity, value) => text = text.replaceAll(entity, value));
  return text;
}

/// اسم المصدر اللي بيتعرض للمستخدم. الرمز الداخلي مايبانش في الواجهة أبدًا.
String sourceLabel(String source) {
  switch (source.trim().toLowerCase()) {
    case 'facebook_fast':
    case 'facebook':
      return 'فيسبوك';
    case 'tiktok_fast':
    case 'tiktok':
      return 'تيك توك';
    case 'youtube':
      return 'يوتيوب';
    default:
      return '';
  }
}

/// الأرقام العربية الهندية. الواجهة عربية بالكامل، و«481 ألف» وسط نص عربي
/// بتتقرا غلط وبتقلب ترتيب الرقم مع الألف.
const String _arabicDigitTable = '٠١٢٣٤٥٦٧٨٩';

String arabicDigits(String text) {
  final buffer = StringBuffer();
  for (final rune in text.runes) {
    if (rune >= 0x30 && rune <= 0x39) {
      buffer.write(_arabicDigitTable[rune - 0x30]);
    } else {
      buffer.writeCharCode(rune);
    }
  }
  return buffer.toString();
}

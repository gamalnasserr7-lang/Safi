import '../models/models.dart';
import 'subtitles.dart';
import 'youtube_links.dart';

/// اختيار واحد لكل الفيديوهات المختارة: جودة واحدة بتتطبّق على الكل.
///
/// مفيش فحص لكل فيديو قبل ما الصفحة تفتح. الاختيار بيتحوّل لاختيار yt-dlp
/// (`height` مع سقوط لأقرب جودة أقل، أو أعلى المتاح) وقت التنزيل نفسه،
/// فالصفحة بتفتح على طول والدوسة عليها مابتفضلش مستنية دقيقة.
class BulkQuality {
  const BulkQuality({
    required this.id,
    required this.label,
    required this.sub,
    this.height,
    this.audioFormat,
    this.audioQuality,
  });

  final String id;
  final String label;
  final String sub;

  /// الطول المطلوب. null معناها «أفضل جودة متاحة».
  final int? height;
  final String? audioFormat;
  final String? audioQuality;

  bool get isAudio => audioFormat != null;

  /// الخيار اللي الطابور بيمشي عليه. `formatId` فاضي عن قصد: المحرك هو اللي
  /// بيختار الصف المناسب لكل فيديو لوحده.
  FormatOption toOption() => FormatOption(
    id: id,
    label: label,
    sub: sub,
    kind: isAudio ? FormatKind.audio : FormatKind.video,
    height: height,
    audioFormat: audioFormat,
    audioQuality: audioQuality,
  );
}

/// الترتيب اللي المستخدم شايفه: أفضل جودة الأول، وبعدها الطولات، والصوت آخر
/// حاجة (زي شيت الجودة الواحد).
const List<BulkQuality> bulkQualities = <BulkQuality>[
  BulkQuality(id: 'best', label: 'أفضل جودة', sub: 'أعلى جودة فيها صوت'),
  BulkQuality(id: '1080', label: '1080p', sub: 'أو أقرب أقل', height: 1080),
  BulkQuality(id: '720', label: '720p', sub: 'أو أقرب أقل', height: 720),
  BulkQuality(id: '480', label: '480p', sub: 'أو أقرب أقل', height: 480),
  BulkQuality(id: '360', label: '360p', sub: 'أو أقرب أقل', height: 360),
  BulkQuality(
    id: 'mp3',
    label: 'صوت فقط MP3',
    sub: 'ملف MP3',
    audioFormat: 'mp3',
    audioQuality: '192',
  ),
  BulkQuality(
    id: 'm4a',
    label: 'صوت فقط M4A',
    sub: 'بدون تحويل',
    audioFormat: 'm4a',
    audioQuality: '0',
  ),
];

/// ترجمة واحدة لكل العناصر. فاضية معناها «من غير ترجمة».
///
/// الكود لوحده كفاية: المحرك هو اللي بينزّل ملف الترجمة (`--sub-langs`)،
/// والتطبيق بيلاقي الملف جنب الفيديو. مفيش داعي نفحص كل فيديو عشان نعرف
/// ترجماته قبل التنزيل.
const SubtitleTrack bulkArabicSubtitle = SubtitleTrack(
  code: 'ar',
  name: 'العربية',
);

/// الترجمة الإنجليزية: نفس الخط (ملف جنب الفيديو + نص في الترجمات)، لكن
/// اللغة اللي بتتطلب من يوتيوب غير. القايمة دي اللي الشيت الجماعي بيعرضها.
const SubtitleTrack bulkEnglishSubtitle = SubtitleTrack(
  code: 'en',
  name: 'English',
);

const List<SubtitleTrack> bulkSubtitleLanguages = <SubtitleTrack>[
  bulkArabicSubtitle,
  bulkEnglishSubtitle,
];

/// جودة الصف في الطابور كمفتاح واحد. الصفوف اللي جاية من الشيت عندها
/// `formatId`، والصفوف الجديدة (الجماعي) ماعندهاش، فبتتقارن بالطول أو
/// بالصيغة — من غير كده كل الصفوف بلا `formatId` كانت بتتحسب نسخة من بعض.
String bulkQualityKey(FormatOption option) {
  final formatId = option.formatId;
  if (formatId != null && formatId.isNotEmpty) return formatId;
  return qualityKeyOf(
    isAudio: option.kind == FormatKind.audio,
    height: option.height,
    audioFormat: option.audioFormat,
    audioQuality: option.audioQuality,
  );
}

/// نفس المفتاح لصف محفوظ في القايمة.
String bulkRowQualityKey(DownloadItem item) {
  final formatId = item.formatId;
  if (formatId != null && formatId.isNotEmpty) return formatId;
  return qualityKeyOf(
    isAudio: item.isAudio,
    height: item.height,
    audioFormat: item.audioFormat,
    audioQuality: item.audioQuality,
  );
}

String qualityKeyOf({
  required bool isAudio,
  int? height,
  String? audioFormat,
  String? audioQuality,
}) {
  if (isAudio) return 'audio:${audioFormat ?? ''}:${audioQuality ?? ''}';
  return 'h:${height ?? 0}';
}

/// نتيجة تجهيز دفعة واحدة: اللي هيتضاف، واللي اتخطّى لأنه موجود بالفعل.
class BulkPlan {
  const BulkPlan({required this.fresh, required this.skipped});

  final List<PlaylistItem> fresh;
  final List<PlaylistItem> skipped;

  int get addedCount => fresh.length;
  int get skippedCount => skipped.length;
}

/// كل عنصر بيتقرر لوحده: عنصر مكرر بيتخطى هو بس، والدفعة كلها بتكمل.
///
/// والتكرار جوّه الدفعة نفسها (نفس الرابط مرتين) بيتحسب مرة واحدة.
BulkPlan planBulkQueue(
  List<PlaylistItem> items, {
  required bool Function(PlaylistItem item) isDuplicate,
}) {
  final fresh = <PlaylistItem>[];
  final skipped = <PlaylistItem>[];
  final seen = <String>{};
  for (final item in items) {
    final key = probeCacheKey(item.url);
    if (!seen.add(key) || isDuplicate(item)) {
      skipped.add(item);
      continue;
    }
    fresh.add(item);
  }
  return BulkPlan(fresh: fresh, skipped: skipped);
}

/// سطر واحد بعد الدوس: كام اتضاف وكام اتخطى، من غير ما الدفعة كلها تسقط.
String bulkSnackText({required int added, required int skipped}) {
  if (skipped <= 0) return 'اتضاف $added للطابور.';
  if (added <= 0) return 'اللي اخترته موجود في الطابور خلاص.';
  return 'اتضاف $added، وتخطّى $skipped موجود بالفعل.';
}

/// فيديو ٤٥ دقيقة أو أكتر معناه إظهار ترجمة طويل جدًا: سطر واحد قبل ما يبدأ،
/// مش مفاجأة بعد نص ساعة.
const int bulkLongSeconds = 45 * 60;

bool bulkHasLongItem(List<PlaylistItem> items, {int threshold = bulkLongSeconds}) {
  for (final item in items) {
    final seconds = item.durationSeconds;
    if (seconds != null && seconds >= threshold) return true;
  }
  return false;
}

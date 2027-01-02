/// اختيار المسارين اللي بيتنزّلوا ويتدمجوا في ملف واحد.
///
/// الشيت بقى شيت تنزيل: صف الفيديو معناه «الجودة دي، ملف فيه صوت وصورة».
/// رد InnerTube بيدّي الفيديو والصوت منفصلين، فالتنزيل بيجيب الاتنين ويدمجهم
/// بـffmpeg (المحزوم جوّه التطبيق) من غير إعادة ترميز.
library;

import '../models/models.dart';
import 'quality_rows.dart';

/// أقل حجم معقول لملف صوت: تحت كده الملف ناقص أو صفحة خطأ.
const int minAudioBytes = 16 * 1024;

/// صف الصوت اللي يتدمج مع الفيديو.
///
/// بيختار أكبر صف صوت عنده رابط تشغيل (أعلى bitrate في العادة، والمقاس هنا
/// أقرب دليل عندنا لأن الرد مابيجيبش الـbitrate في الصفوف). بيرجّع null لو
/// مفيش صوت صالح: ساعتها الصف مايتعرضش أصلًا، مش يتعرض ويفشل.
FormatOption? audioRowFor(List<FormatOption> formats) {
  FormatOption? best;
  for (final option in formats) {
    if (option.kind != FormatKind.audio) continue;
    final url = option.playUrl;
    if (url == null || url.trim().isEmpty) continue;
    if (best == null || (option.sizeBytes ?? 0) > (best.sizeBytes ?? 0)) {
      best = option;
    }
  }
  return best;
}

/// رابط الصوت اللي بيتنزّل مع الصف المختار.
///
/// لازم من نفس اللقطة اللي الصف اتعرض منها، مش من الحالة الحيّة وقت الضغط:
/// `mergeFormatsEvent` بيستبدل قايمة الجودات بقايمة المحرك، وصفوف المحرك
/// مالهاش `playUrl`. ساعتها `audioRowFor` بترجّع null، والدمج بيترفض فورًا
/// (BAD_ARGS) والعنصر بيقف من غير سبب ظاهر.
String? audioUrlForDownload({
  required FormatOption row,
  required List<FormatOption> sheetFormats,
}) {
  if (row.kind == FormatKind.audio) return null;
  final formatId = row.formatId;
  // صف المحرك بيتنزّل بـformatId، ومش محتاج مسار صوت.
  if (formatId != null && formatId.isNotEmpty) return null;
  return audioRowFor(sheetFormats)?.playUrl;
}

/// الصف ده ينفع يتنزّل كملف فيه صوت وصورة؟
///
/// شرطين: فيه رابط فيديو، وفيه صف صوت يندمج معاه. الصفوف اللي جاية من
/// المحرك (`formatId`) مسارها مختلف وبتتنزّل زي ما هي.
bool canDeliverMerged(FormatOption video, List<FormatOption> formats) {
  if (video.kind != FormatKind.video) return false;
  // صف من المحرك: بيتنزّل زي ما هو بـformatId، ومحتاجهوش مسار صوت منفصل.
  final formatId = video.formatId;
  if (formatId != null && formatId.isNotEmpty) return true;
  // صف من رد InnerTube: لازم رابط فيديو ومسار صوت يندمج معاه.
  final url = video.playUrl;
  if (url == null || url.trim().isEmpty) return false;
  return audioRowFor(formats) != null;
}

/// الصفوف اللي الشيت يعرضها فعلًا: الجودات المعروفة الأربعة، وبس اللي ينفع
/// يتنزّل كملف فيه صوت وصورة.
///
/// القاعدة اللي طلبها صاحب التطبيق: الجودة اللي مش هتتسلّم ماتظهرش أصلًا،
/// بدل ما تظهر وتفشل لما يدوس. الشيت لسه شيت تنزيل، مش قايمة استكشاف.
List<FormatOption> deliverableVideoRows(List<FormatOption> formats) =>
    topVideoRows(
      formats,
    ).where((row) => canDeliverMerged(row, formats)).toList(growable: false);

/// أوامر ffmpeg للدمج: نسخ بدون إعادة ترميز، وملف قابل للتقديم في المشغّلات.
List<String> mergeArgs({
  required String videoPath,
  required String audioPath,
  required String outputPath,
}) => <String>[
  '-y',
  '-i',
  videoPath,
  '-i',
  audioPath,
  // ترتيب المسارات في الملف الناتج: صورة من الأول، وصوت من التاني.
  '-map',
  '0:v:0',
  '-map',
  '1:a:0',
  '-c',
  'copy',
  // الـmoov قدام: الملف يبدأ يتشغّل قبل ما يتقرأ كله.
  '-movflags',
  '+faststart',
  outputPath,
];

/// اسم الملف الناتج: عنوان الفيديو + الجودة، من غير حروف ممنوعة على التخزين.
String mergedFileName(String title, String quality) {
  final clean = title
      .replaceAll(RegExp(r'[\\/:*?"<>|\n\r\t]'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  final base = clean.isEmpty ? 'فيديو' : clean;
  final trimmed = base.length <= 80 ? base : base.substring(0, 80).trim();
  final label = quality.trim().isEmpty ? '' : ' ${quality.trim()}';
  return '$trimmed$label.mp4';
}

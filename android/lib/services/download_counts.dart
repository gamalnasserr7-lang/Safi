/// عدّادات شاشة التنزيلات: خمس شرائح بتطابق اللي تحت كل واحدة بالحرف.
///
/// القاعدة اللي المستخدم بيحس بيها: مجموع الشرائح لازم يساوي «الكل».
/// الشريحة الخامسة (متوقف) كانت بتلمّ «في الانتظار» كمان، فصف لسه مابدأش
/// كان بيظهر تحت «متوقف» — وده غلط. الشغل الحقيقي دلوقتي: شغّال = بيشتغل
/// أو مستني دوره، ومتوقف = وقفه المستخدم أو ألغاه.
library;

import '../models/models.dart';

/// شرائح شاشة التنزيلات الخمس.
enum DownloadBucket { live, done, failed, stopped }

class DownloadCounts {
  const DownloadCounts({
    required this.total,
    required this.live,
    required this.done,
    required this.failed,
    required this.stopped,
  });

  final int total;
  final int live;
  final int done;
  final int failed;

  /// متوقف مؤقتًا أو ملغي — مش «في الانتظار».
  final int stopped;

  /// الشرائح الخمس بترتيب الشاشة: الكل · شغّال · تم · فشل · متوقف.
  List<int> get chips => <int>[total, live, done, failed, stopped];
}

/// الشريحة الأولى (شغّال) بتضم اللي مستني دوره: التنزيل شغّال في الطابور
/// حتى لو لسه مابدأش، ومش صح يبان «متوقف».
bool countsAsLive(DownloadItem item) => item.isLive || item.isQueued;

/// متوقف أو ملغي.
bool countsAsStopped(DownloadItem item) =>
    item.phase == DownloadPhase.paused ||
    item.phase == DownloadPhase.cancelled;

/// الشريحة اللي الصف بينتمي لها. **دالة كاملة**: كل صف بيرجع شريحة واحدة
/// بالظبط، مفيش صف بيقع بين الشرائح.
///
/// ده كان العيب الحقيقي: العدّاد كان بيصنّف بحالة، والقايمة كانت بتصنّف
/// بشرط تاني (countsAsLive بتضم المتوقف)، فصف متوقف كان بيظهر في تاب
/// «شغّال» ويُحسب في «متوقف»، و«الكل» ماكانش بيساوي المجموع.
DownloadBucket bucketOf(DownloadItem item) {
  if (item.phase == DownloadPhase.done) return DownloadBucket.done;
  if (item.phase == DownloadPhase.failed) return DownloadBucket.failed;
  if (countsAsStopped(item)) return DownloadBucket.stopped;
  // أي حالة تانية (في الطابور، شغّال، أو حالة تتضاف بعدين) = شغّال:
  // الشريحة الافتراضية آمنة، والصف مش بيختفي.
  return DownloadBucket.live;
}

DownloadCounts downloadCounts(List<DownloadItem> items) {
  var live = 0;
  var done = 0;
  var failed = 0;
  var stopped = 0;
  for (final item in items) {
    switch (bucketOf(item)) {
      case DownloadBucket.live:
        live++;
      case DownloadBucket.done:
        done++;
      case DownloadBucket.failed:
        failed++;
      case DownloadBucket.stopped:
        stopped++;
    }
  }
  return DownloadCounts(
    total: items.length,
    live: live,
    done: done,
    failed: failed,
    stopped: stopped,
  );
}

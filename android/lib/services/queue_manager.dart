import '../models/models.dart';

/// منطق الطابور لوحده، من غير واجهة ولا قنوات، عشان يتختبر على طول.
///
/// القاعدة: العناصر اللي في القائمة بترتيبها هي ترتيب الطابور. أول عنصر
/// «في الانتظار» هو اللي بيبدأ، ولما تنزيل يخلص أو يفشل أو يتلغي بيتنادى
/// `pump` تاني فيبدأ اللي بعده.
class QueueManager {
  QueueManager({required this.onStart, int limit = 1, int directLimit = 2})
      : _limit = limit.clamp(minLimit, maxLimit),
        _directLimit = directLimit.clamp(minDirectLimit, maxDirectLimit);

  /// سقف ثابت جوه الطابور: اتنين في نفس الوقت. الرقم مش إعداد للمستخدم
  /// ومفيش واجهة بتغيّره — هو نفس سقف المحرك (`MAX_PARALLEL_DOWNLOADS` في
  /// YtdlpPlugin)، وكل تنزيل فيه بايثون وffmpeg، فأكتر من كده على جهاز
  /// متوسط بيخلّي النظام يقتل التطبيق.
  static const int minLimit = 1;
  static const int maxLimit = 2;

  /// سقف المسار المباشر (HTTP من غير بايثون): المستخدم بيظبطه من إعدادات
  /// التنزيل لحد ٥. السقف ده مايتخطاش ٥ مهما كان الرقم المحفوظ.
  static const int minDirectLimit = 1;
  static const int maxDirectLimit = 5;

  /// بيتنادى لما عنصر يبقى دوره، بعد ما حالته تتحول لـ`running`.
  final void Function(DownloadItem item) onStart;

  int _limit;
  int get limit => _limit;

  int _directLimit;

  /// سقف التنزيلات المباشرة في نفس الوقت (من إعدادات التنزيل).
  int get directLimit => _directLimit;
  set directLimit(int value) =>
      _directLimit = value.clamp(minDirectLimit, maxDirectLimit);

  /// تغيير الحد الداخلي (بيستخدمه الاختبار). الرقم بيتحصر بين ١ و٢،
  /// والقيمة الغريبة بتترجع للحد الأقصى أو الأدنى زي ما هي.
  set limit(int value) => _limit = value.clamp(minLimit, maxLimit);

  int runningCount(List<DownloadItem> items) => items.where((item) => item.isActive).length;

  /// عناصر الانتظار بترتيبها في القائمة.
  List<DownloadItem> waiting(List<DownloadItem> items) =>
      items.where((item) => item.isQueued).toList();

  /// بيبدأ من أول الطابور لحد ما يتملى المكان المتاح.
  ///
  /// المتوقّف مؤقتًا مابيتحسبش شغّال ومابيتحركش من مكانه: التكميل قرار
  /// المستخدم مش الطابور.
  /// بيبدأ من أول الطابور، بس بعدّادين:
  ///
  /// - المسار المباشر (HTTP) سقفه [directLimit] — لحد ٥ زي ما المستخدم ظبط.
  /// - المحرك (بايثون + yt-dlp + ffmpeg) سقفه [limit] — ٢، لأن كل تنزيل
  ///   فيه عمليتين تقيلتين على الجهاز.
  ///
  /// السقفين منفصلين عن قصد: خمسة صفوف مباشرة مش هتزحم بايثون، وصف المحرك
  /// اللي مستني مابيتحسبش على المباشر. العنصر اللي سقفه مليان بيتخطى
  /// (continue) مش بيوقف الطابور كله.
  void pump(List<DownloadItem> items, {bool Function(DownloadItem)? isDirect}) {
    var engineRunning = 0;
    var directRunning = 0;
    for (final item in items) {
      if (!item.isActive) continue;
      if (isDirect?.call(item) ?? false) {
        directRunning += 1;
      } else {
        engineRunning += 1;
      }
    }
    for (final item in waiting(items)) {
      final direct = isDirect?.call(item) ?? false;
      if (direct) {
        if (directRunning >= _directLimit) continue;
      } else {
        if (engineRunning >= _limit) continue;
      }
      item.phase = DownloadPhase.running;
      if (direct) {
        directRunning += 1;
      } else {
        engineRunning += 1;
      }
      onStart(item);
    }
  }

  /// تحريك عنصر مستني خطوة لفوق (-1) أو لتحت (+1) بين عناصر الانتظار بس.
  bool move(List<DownloadItem> items, DownloadItem item, int delta) {
    if (delta == 0) return false;
    final queue = waiting(items);
    final from = queue.indexOf(item);
    if (from == -1) return false;
    final to = from + delta;
    if (to < 0 || to >= queue.length) return false;

    final source = items.indexOf(queue[from]);
    final target = queue[to];
    if (source == -1) return false;
    final moved = items.removeAt(source);
    final targetIndex = items.indexOf(target);
    if (targetIndex == -1) {
      items.insert(source, moved);
      return false;
    }
    items.insert(delta > 0 ? targetIndex + 1 : targetIndex, moved);
    return true;
  }

  /// هل العنصر ده يقدر يتحرك لفوق؟
  bool canMoveUp(List<DownloadItem> items, DownloadItem item) {
    final queue = waiting(items);
    final index = queue.indexOf(item);
    return index > 0;
  }

  /// هل العنصر ده يقدر يتحرك لتحت؟
  bool canMoveDown(List<DownloadItem> items, DownloadItem item) {
    final queue = waiting(items);
    final index = queue.indexOf(item);
    return index != -1 && index < queue.length - 1;
  }
}

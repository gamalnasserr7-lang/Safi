import '../models/models.dart';

/// منطق الطابور لوحده، من غير واجهة ولا قنوات، عشان يتختبر على طول.
///
/// القاعدة: العناصر اللي في القائمة بترتيبها هي ترتيب الطابور. أول عنصر
/// «في الانتظار» هو اللي بيبدأ، ولما تنزيل يخلص أو يفشل أو يتلغي بيتنادى
/// `pump` تاني فيبدأ اللي بعده.
class QueueManager {
  QueueManager({required this.onStart, int limit = 1})
      : _limit = limit.clamp(minLimit, maxLimit);

  /// أقل وأكتر عدد تنزيلات في نفس الوقت.
  static const int minLimit = 1;
  static const int maxLimit = 5;

  /// بيتنادى لما عنصر يبقى دوره، بعد ما حالته تتحول لـ`running`.
  final void Function(DownloadItem item) onStart;

  int _limit;
  int get limit => _limit;

  /// تغيير الحد. الرقم بيتحصر بين ١ و٥، والقيمة الغريبة بتترجع للحد الأقصى
  /// أو الأدنى زي ما هي.
  set limit(int value) => _limit = value.clamp(minLimit, maxLimit);

  int runningCount(List<DownloadItem> items) => items.where((item) => item.isActive).length;

  /// عناصر الانتظار بترتيبها في القائمة.
  List<DownloadItem> waiting(List<DownloadItem> items) =>
      items.where((item) => item.isQueued).toList();

  /// بيبدأ من أول الطابور لحد ما يتملى المكان المتاح.
  ///
  /// المتوقّف مؤقتًا مابيتحسبش شغّال ومابيتحركش من مكانه: التكميل قرار
  /// المستخدم مش الطابور.
  void pump(List<DownloadItem> items) {
    var running = runningCount(items);
    for (final item in waiting(items)) {
      if (running >= _limit) return;
      item.phase = DownloadPhase.running;
      running += 1;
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

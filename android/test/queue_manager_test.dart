import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/queue_manager.dart';

DownloadItem _item(String id, {DownloadPhase phase = DownloadPhase.queued}) => DownloadItem(
      id: id,
      title: 'فيديو $id',
      label: '1080p · MP4',
      phase: phase,
      url: 'https://example.com/$id',
    );

void main() {
  late List<String> started;

  QueueManager manager({int limit = 1}) {
    started = <String>[];
    return QueueManager(limit: limit, onStart: (item) => started.add(item.id));
  }

  test('ثلاث روابط: الأول بيبدأ والباقي في الانتظار بترتيبهم', () {
    final queue = manager();
    final items = [_item('a'), _item('b'), _item('c')];

    queue.pump(items);

    expect(started, ['a']);
    expect(items.map((item) => item.phase).toList(), [
      DownloadPhase.running,
      DownloadPhase.queued,
      DownloadPhase.queued,
    ]);
  });

  test('لما الأول يخلص بيبدأ اللي بعده، وبعدها اللي بعده', () {
    final queue = manager();
    final items = [_item('a'), _item('b'), _item('c')];
    queue.pump(items);

    items[0].phase = DownloadPhase.done;
    queue.pump(items);
    expect(started, ['a', 'b']);
    expect(items[2].phase, DownloadPhase.queued);

    items[1].phase = DownloadPhase.failed;
    queue.pump(items);
    expect(started, ['a', 'b', 'c']);
    expect(items[2].phase, DownloadPhase.running);
  });

  test('الإلغاء بيفتح مكان في الطابور', () {
    final queue = manager();
    final items = [_item('a'), _item('b')];
    queue.pump(items);
    items[0].phase = DownloadPhase.cancelled;
    queue.pump(items);
    expect(started, ['a', 'b']);
  });

  test('حد ٥ بيبدأ خمسة على طول والسادس يستنى', () {
    final queue = manager(limit: 5);
    final items = [
      _item('a'),
      _item('b'),
      _item('c'),
      _item('d'),
      _item('e'),
      _item('f'),
    ];
    queue.pump(items);
    expect(started, ['a', 'b', 'c', 'd', 'e']);
    expect(items[5].phase, DownloadPhase.queued);
  });

  test('الحد بيتحصر بين ١ و٥', () {
    final queue = manager(limit: 9);
    expect(queue.limit, 5);
    queue.limit = 0;
    expect(queue.limit, 1);
    queue.limit = 4;
    expect(queue.limit, 4);
    queue.limit = 5;
    expect(queue.limit, 5);
  });

  test('المتوقف مؤقتًا مابيتحسبش شغّال ومابيتحركش لوحده', () {
    final queue = manager();
    final items = [
      _item('a', phase: DownloadPhase.paused),
      _item('b'),
      _item('c'),
    ];
    queue.pump(items);
    expect(started, ['b']);
    expect(items[0].phase, DownloadPhase.paused);
    expect(items[2].phase, DownloadPhase.queued);
  });

  test('الترتيب: قدّم وأخّر بين عناصر الانتظار بس', () {
    final queue = manager();
    final items = [_item('a'), _item('b'), _item('c')];
    queue.pump(items); // a running

    expect(queue.canMoveUp(items, items[1]), isFalse);
    expect(queue.canMoveDown(items, items[1]), isTrue);
    expect(queue.canMoveDown(items, items[2]), isFalse);

    expect(queue.move(items, items[2], -1), isTrue);
    expect(items.map((item) => item.id).toList(), ['a', 'c', 'b']);

    items[0].phase = DownloadPhase.done;
    queue.pump(items);
    expect(started, ['a', 'c']);
  });

  test('العنصر الشغال مابيتحركش في الطابور', () {
    final queue = manager();
    final items = [_item('a'), _item('b')];
    queue.pump(items);
    expect(queue.move(items, items[0], 1), isFalse);
  });
}

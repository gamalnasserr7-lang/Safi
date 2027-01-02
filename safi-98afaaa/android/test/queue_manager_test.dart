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

  test('حد ٢ بيبدأ اتنين على طول والتالت يستنى', () {
    final queue = manager(limit: 2);
    final items = [
      _item('a'),
      _item('b'),
      _item('c'),
    ];
    queue.pump(items);
    expect(started, ['a', 'b']);
    expect(items[2].phase, DownloadPhase.queued);
  });

  test('حد ٥ (سقف الإعدادات) بيبدأ خمسة في نفس الوقت', () {
    // طلب المستخدم: «لو حملت فيديوهين بيفشلو، المفروض معايا لحد خمسة».
    // المحرك سقفه بقى ٥ والطابور بيوصل الرقم ده للمحرك من الإعدادات.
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
    queue.limit = 3;
    expect(queue.limit, 3);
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

  group('عدّادين: المباشر والمحرك', () {
    DownloadItem row(String id, {String? playUrl}) => DownloadItem(
          id: id,
          title: id,
          label: '1080p · MP4',
          phase: DownloadPhase.queued,
          playUrl: playUrl,
        );

    bool isDirect(DownloadItem item) => (item.playUrl ?? '').isNotEmpty;

    test('خمسة مباشرين بيبدأوا مع بعض لما السقف ٥', () {
      final started = <String>[];
      final queue = QueueManager(onStart: (item) => started.add(item.id), directLimit: 5);
      final items = <DownloadItem>[
        for (var i = 0; i < 7; i++) row('d$i', playUrl: 'https://googlevideo/x$i'),
      ];
      queue.pump(items, isDirect: isDirect);
      expect(started.length, 5);
      expect(items.where((item) => item.phase == DownloadPhase.queued).length, 2);
    });

    test('المحرك بيفضل سقفه ٢ مهما كان سقف المباشر', () {
      final started = <String>[];
      final queue = QueueManager(onStart: (item) => started.add(item.id), limit: 2, directLimit: 5);
      final items = <DownloadItem>[for (var i = 0; i < 4; i++) row('e$i')];
      queue.pump(items, isDirect: isDirect);
      expect(started.length, 2);
    });

    test('صف المحرك المستني مابيمنعش المباشرين', () {
      final started = <String>[];
      final queue = QueueManager(onStart: (item) => started.add(item.id), limit: 2, directLimit: 3);
      final items = <DownloadItem>[
        row('e0'),
        row('e1'),
        row('e2'),
        row('d0', playUrl: 'https://googlevideo/a'),
        row('d1', playUrl: 'https://googlevideo/b'),
      ];
      queue.pump(items, isDirect: isDirect);
      // المحرك امتلأ (٢) لكن المباشرين بدأوا برضه.
      expect(started, containsAll(<String>['d0', 'd1']));
      expect(started.length, 4);
    });

    test('السقف المباشر بيتحصر بين ١ و٥', () {
      final queue = QueueManager(onStart: (_) {}, directLimit: 99);
      expect(queue.directLimit, 5);
      queue.directLimit = 0;
      expect(queue.directLimit, 1);
    });
  });
}
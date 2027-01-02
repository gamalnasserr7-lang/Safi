import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/player_queue_drawer.dart';

const List<PlayerQueueItem> _items = <PlayerQueueItem>[
  PlayerQueueItem(title: 'الأول', url: 'https://youtu.be/a'),
  PlayerQueueItem(title: 'التاني', url: 'https://youtu.be/b', isLocal: true),
  PlayerQueueItem(title: 'التالت', url: 'https://youtu.be/c'),
];

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: child),
      ),
    );

void main() {
  testWidgets('الدرج بيعرض القايمة واللي شغّال معلام', (tester) async {
    await tester.pumpWidget(_host(PlayerQueueDrawer(
      items: _items,
      currentIndex: 1,
      onPick: (_) {},
    )));
    expect(find.text('الأول'), findsOneWidget);
    expect(find.text('التاني'), findsOneWidget);
    expect(find.text('التالت'), findsOneWidget);
    // اللي شغّال بس هو اللي معاه مؤشّر التشغيل.
    expect(find.byIcon(Icons.equalizer_rounded), findsOneWidget);
  });

  testWidgets('الدوسة على صف بترجّع رقمه', (tester) async {
    final picked = <int>[];
    await tester.pumpWidget(_host(PlayerQueueDrawer(
      items: _items,
      currentIndex: 0,
      onPick: picked.add,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('player-queue-item-2')));
    await tester.pump();
    expect(picked, <int>[2]);
  });

  testWidgets('الملف المحلي معلام في الدرج', (tester) async {
    await tester.pumpWidget(_host(PlayerQueueDrawer(
      items: _items,
      currentIndex: 0,
      onPick: (_) {},
    )));
    expect(find.byIcon(Icons.offline_pin_outlined), findsOneWidget);
  });

  testWidgets('القفل بيقفل الدرج', (tester) async {
    var closed = 0;
    await tester.pumpWidget(_host(PlayerQueueDrawer(
      items: _items,
      currentIndex: 0,
      onPick: (_) {},
      onClose: () => closed++,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('player-queue-close')));
    await tester.pump();
    expect(closed, 1);
  });

  test('التنقل في القايمة نفس قاعدة التالي/السابق', () {
    expect(queueStep(index: 0, delta: 1, length: 3, repeatAll: false), 1);
    expect(queueStep(index: 2, delta: 1, length: 3, repeatAll: false), isNull);
    expect(queueStep(index: 2, delta: 1, length: 3, repeatAll: true), 0);
    expect(queueStep(index: 0, delta: -1, length: 3, repeatAll: true), 2);
  });

  test('عنوان المكان في القايمة', () {
    expect(queuePositionLabel(0, 3), '1 من 3');
    expect(queuePositionLabel(2, 3), '3 من 3');
    expect(queuePositionLabel(0, 0), '');
  });
}

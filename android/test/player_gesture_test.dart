import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/player_chrome.dart';

/// لمسة واحدة مابتقدّش الفيديو: بتظهر الأدوات وخلاص. القفزة على الدوسة
/// المزدوجة، والدوسات السريعة بتتجمع.
void main() {
  Future<List<int>> pump(WidgetTester tester) async {
    final seeks = <int>[];
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: PlayerChrome(
            captionBottom: 0,
            playing: true,
            tapSeek: 10,
            onTapSeek: seeks.add,
            overlay: (context, visible, locked, wake, toggleLock) => const SizedBox(),
            child: const SizedBox.expand(),
          ),
        ),
      ),
    );
    await tester.pump();
    return seeks;
  }

  testWidgets('لمسة واحدة على التلت اليمين مابتقدّش', (tester) async {
    final seeks = await pump(tester);
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 500));
    expect(seeks, isEmpty);
  });

  testWidgets('دوسة مزدوجة بتقدّم عشر ثواني', (tester) async {
    final seeks = await pump(tester);
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(seeks, <int>[10]);
  });

  testWidgets('دوسة مزدوجة على الشمال بترجّع عشر ثواني', (tester) async {
    final seeks = await pump(tester);
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-back')));
    await tester.pump(const Duration(milliseconds: 60));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-back')));
    await tester.pump(const Duration(milliseconds: 400));
    expect(seeks, <int>[-10]);
  });

  testWidgets('مقفول: الدوسة المزدوجة مابتقدّمش ولا بتأخّر', (tester) async {
    final seeks = await pump(tester);
    // نقفل من الزرار: الشريط بيختفي، والقفل بيفضل ظاهر.
    await tester.tap(find.byKey(const ValueKey<String>('player-lock')));
    await tester.pump();

    // الدوسة المزدوجة على التلت الشمال واليمين وهي مقفولة: مفيش قفزة.
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-back')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-back')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(seeks, isEmpty, reason: 'القفل لازم يمنع التقديم والتأخير');

    // والفك بيرجّع السلوك زي ما كان.
    await tester.tap(find.byKey(const ValueKey<String>('player-lock')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 50));
    await tester.tap(find.byKey(const ValueKey<String>('player-seek-forward')));
    await tester.pump(const Duration(milliseconds: 50));
    expect(seeks, isNotEmpty);
  });
}

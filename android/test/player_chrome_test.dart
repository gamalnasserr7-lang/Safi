import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/player_chrome.dart';

Widget _host({
  required bool playing,
  bool autoHide = false,
  bool locked = false,
  ValueChanged<bool>? onLocked,
}) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: PlayerChrome(
            playing: playing,
            autoHide: autoHide,
            locked: locked,
            onLocked: onLocked,
            child: const ColoredBox(color: Colors.black),
            overlay: (context, visible, locked, wake, toggleLock) => Align(
              alignment: Alignment.bottomCenter,
              child: SizedBox(
                key: const ValueKey<String>('player-overlay'),
                height: 40,
                child: const Text('شريط'),
              ),
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('الشريط بيظهر في الأول', (tester) async {
    await tester.pumpWidget(_host(playing: true));
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsOneWidget);
  });

  testWidgets('لمسة على الفيديو بتخفي الشريط ولمسة تانية بترجّعه', (tester) async {
    await tester.pumpWidget(_host(playing: true));
    await tester.tap(find.byKey(const ValueKey<String>('player-tap-layer')));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsNothing);
    await tester.tap(find.byKey(const ValueKey<String>('player-tap-layer')));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsOneWidget);
  });

  testWidgets('القفل بيخفي الشريط وبيمنع اللمس، وفكه بيرجّعه', (tester) async {
    var locked = false;
    await tester.pumpWidget(_host(
      playing: true,
      onLocked: (value) => locked = value,
    ));
    await tester.tap(find.byKey(const ValueKey<String>('player-lock')));
    await tester.pump();
    expect(locked, isTrue);
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsNothing);

    // لمسة على الفيديو وهي مقفولة: مفيش حاجة بتحصل.
    await tester.tap(find.byKey(const ValueKey<String>('player-tap-layer')));
    await tester.pump();
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsNothing);

    // زرار القفل نفسه بيفضل ظاهر عشان يفك.
    await tester.tap(find.byKey(const ValueKey<String>('player-lock')));
    await tester.pump();
    expect(locked, isFalse);
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsOneWidget);
  });

  testWidgets('الإخفاء التلقائي بعد ٣ ثواني وهو شغّال', (tester) async {
    await tester.pumpWidget(_host(playing: true, autoHide: true));
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsOneWidget);
    await tester.pump(const Duration(seconds: 4));
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsNothing);
  });

  testWidgets('واقف: الشريط مابيختفيش لوحده', (tester) async {
    await tester.pumpWidget(_host(playing: false, autoHide: true));
    await tester.pump(const Duration(seconds: 6));
    expect(find.byKey(const ValueKey<String>('player-overlay')), findsOneWidget);
  });
}

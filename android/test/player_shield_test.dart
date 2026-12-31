import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/player_screen.dart';

void main() {
  testWidgets('مدخل الدرع في المشغّل بيبعت الموضع الحالي', (tester) async {
    int? sent;
    await tester.pumpWidget(MaterialApp(
      home: PlayerScreen(
        title: 'فيديو',
        url: '/storage/emulated/0/Movies/Safi/a.mp4',
        isLocal: true,
        subtitles: const [],
        onShield: (ms) => sent = ms,
      ),
    ));
    await tester.pump();
    // الشريط مخفي وهو واقف؟ بنلمس طبقة الفيديو لإظهاره.
    await tester.tap(find.byKey(const ValueKey<String>('player-tap-layer')));
    await tester.pump(const Duration(milliseconds: 50));
    final button = find.byKey(const ValueKey<String>('player-shield-button'));
    expect(button, findsOneWidget, reason: 'المدخل لازم يكون ظاهر في المشغّل');
    await tester.tap(button);
    await tester.pump();
    expect(sent, isNotNull);
    expect(sent! >= 0, isTrue);
  });

}

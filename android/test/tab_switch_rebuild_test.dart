import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safi_app/app.dart';
import 'package:safi_app/screens/home_screen.dart';

/// تبديل التاب مابيعيدش بناء شاشة البيت.
///
/// الطريقة: بنمسك ويدجت `HomeScreen` اللي في الشجرة قبل التبديل وبعده.
/// لو نفس النسخة (identical) يبقى Flutter عدّى إعادة البناء تمامًا، وده
/// اللي بيخلّي التبديل رخيص. قبل التغيير ده كل دوسة كانت بتعمل setState على
/// التطبيق كله، فالشاشة كانت بتتبني من جديد.
void main() {
  testWidgets('تبديل التاب مرتين مابيعيدش بناء HomeScreen', (tester) async {
    tester.view.physicalSize = const Size(390, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in <String>['safi/ytdlp', 'safi/ytdlp/progress', 'safi/share', 'safi/admin']) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async => null);
    }
    addTearDown(() {
      for (final name in <String>['safi/ytdlp', 'safi/ytdlp/progress', 'safi/share', 'safi/admin']) {
        messenger.setMockMethodCallHandler(MethodChannel(name), null);
      }
    });

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pumpAndSettle();

    final before = tester
        .element(find.byType(HomeScreen, skipOffstage: false))
        .widget;

    await tester.tap(find.text('تنزيل'));
    await tester.pump();
    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    await tester.tap(find.text('المكتبة'));
    await tester.pump();

    final after = tester
        .element(find.byType(HomeScreen, skipOffstage: false))
        .widget;

    expect(identical(before, after), isTrue,
        reason: 'HomeScreen اتبنت من جديد أثناء تبديل التابات');
  });
}

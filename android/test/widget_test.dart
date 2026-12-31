import 'package:flutter/widgets.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:safi_app/app.dart';

/// بيفتح التطبيق ويتخطى صفحة الترحيب (أول تشغيل بس).
Future<void> _openApp(WidgetTester tester) async {
  await tester.pumpWidget(const SafiApp());
  await tester.pumpAndSettle();

  // أول تشغيل: صفحة الترحيب على طول، من غير شاشة تمويه قبلها.
  expect(find.text('يلا نبدأ'), findsOneWidget);
  expect(find.text('صلّي على النبي ﷺ'), findsNothing);
  await tester.tap(find.text('يلا نبدأ'));
  await tester.pump();
}

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    // في الاختبار مفيش بلوجن أندرويد، فبنرد على قناة المحرك بقيمة فاضية.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('safi/ytdlp'),
      (call) async => null,
    );
  });

  testWidgets('الرئيسية بتعرض الاسم وحقل البحث', (tester) async {
    await _openApp(tester);

    // الاسم والتاجلاين في الهيدر الجديد (اتجاه «زجاج»).
    expect(find.text('Safi'), findsOneWidget);
    expect(find.text('حمّل اللي تحبه، بجودتك.'), findsOneWidget);
    expect(find.text('عرض المواقع'), findsOneWidget);
    expect(find.text('الصق رابط للبدء'), findsOneWidget);
  });

  testWidgets('التنقل السفلي بيفتح المكتبة والإعدادات', (tester) async {
    await _openApp(tester);

    await tester.tap(find.text('المكتبة'));
    await tester.pump();
    expect(find.text('مفيش تنزيلات لسه'), findsOneWidget);

    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    expect(find.text('جودة التنزيل الافتراضية'), findsOneWidget);
    expect(find.text('حجب المواقع غير اللائقة'), findsNothing);
  });

  testWidgets('بعد أول تشغيل، شاشة التمويه بتبان في كل فتح', (tester) async {
    // أول تشغيل خلص خلاص، فالتطبيق بيفتح على شاشة التمويه.
    SharedPreferences.setMockInitialValues(<String, Object>{'welcome.done.v1': true});
    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();

    expect(find.text('صلّي على النبي ﷺ'), findsOneWidget);
    expect(find.text('يلا نبدأ'), findsNothing);

    await tester.tap(find.text('صليت'));
    await tester.pumpAndSettle();

    expect(find.text('Safi'), findsOneWidget);
    // الترحيب مابيرجعش تاني، مهما فتحت.
    expect(find.text('يلا نبدأ'), findsNothing);
  });

  testWidgets('الرجوع من الخلفية مابيرجّعش شاشة التمويه', (tester) async {
    SharedPreferences.setMockInitialValues(<String, Object>{'welcome.done.v1': true});
    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('صليت'));
    await tester.pumpAndSettle();
    expect(find.text('Safi'), findsOneWidget);

    // خرج لتطبيق تاني ورجع: الشاشة تفضل زي ما هي، من غير قفل.
    for (final state in <AppLifecycleState>[
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    for (final state in <AppLifecycleState>[
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
      await tester.pump();
    }
    await tester.pumpAndSettle();

    expect(find.text('صلّي على النبي ﷺ'), findsNothing);
    expect(find.text('Safi'), findsOneWidget);
  });
}

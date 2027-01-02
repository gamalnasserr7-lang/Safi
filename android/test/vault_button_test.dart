import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safi_app/app.dart';

/// «بوتون الخزنة مش شغال، بضغط على الفاضي مبيفتحش».
///
/// الدوسة كانت بتوصل للجسر، والجسر بيرجّع فشل صامت (جهاز مالوش قفل، أو نافذة
/// بصمة اتلغت من غير رد)، والدوسة تبان كأنها مابتفتحش حاجة. الاختبار ده
/// بيثبت إن كل مسار بيفتح شاشة أو بيقول للمستخدم حاجة — مفيش مسار ساكت.
void main() {
  const channels = <String>[
    'safi/ytdlp',
    'safi/ytdlp/progress',
    'safi/share',
    'safi/admin',
    'safi/vaultlock',
    'safi/folders',
  ];

  late List<String> unlockCalls;

  Future<void> pumpApp(WidgetTester tester, {required bool secure}) async {
    tester.view.physicalSize = const Size(390, 2600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    unlockCalls = <String>[];
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    for (final name in channels) {
      messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
        if (name == 'safi/vaultlock') {
          unlockCalls.add(call.method);
          if (call.method == 'deviceSecure') return secure;
          // نافذة القفل اتلغت (أو الجهاز مالوش قفل).
          if (call.method == 'unlock') return false;
          return true;
        }
        return null;
      });
    }
    addTearDown(() {
      for (final name in channels) {
        messenger.setMockMethodCallHandler(MethodChannel(name), null);
      }
    });

    SharedPreferences.setMockInitialValues(<String, Object>{});
    await tester.pumpWidget(const SafiApp());
    await tester.pumpAndSettle();
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pumpAndSettle();
  }

  Future<void> openSettingsTab(WidgetTester tester) async {
    await tester.tap(find.byIcon(Icons.settings_outlined).last);
    await tester.pumpAndSettle();
  }

  testWidgets('جهاز مالوش قفل: الدوسة بتفتح شاشة «فعّل قفل الشاشة»',
      (tester) async {
    await pumpApp(tester, secure: false);
    await openSettingsTab(tester);

    await tester.tap(find.text('الخزنة'));
    await tester.pumpAndSettle();

    // شاشة القفل الناقص: نصها وبزرها. مفيش دوسة على الفاضي.
    expect(
      find.textContaining('فعّل رمز قفل الشاشة أو البصمة'),
      findsOneWidget,
    );
    expect(find.text('افتح إعدادات الهاتف'), findsOneWidget);
    // unlock مابتتناداش أصلًا على جهاز مش مقفول.
    expect(unlockCalls.contains('unlock'), isFalse);
  });

  testWidgets('قفل اتلغى: المستخدم بيشوف رسالة، والدوسة التانية بتحاول تاني',
      (tester) async {
    await pumpApp(tester, secure: true);
    await openSettingsTab(tester);

    await tester.tap(find.text('الخزنة'));
    await tester.pumpAndSettle();

    expect(find.textContaining('الخزنة مافتحتش'), findsOneWidget);

    // المحاولة التانية بتنادي unlock من جديد — مفيش «قفل» دائم للزرار.
    await tester.tap(find.text('الخزنة'));
    await tester.pumpAndSettle();
    expect(
      unlockCalls.where((method) => method == 'unlock').length,
      2,
    );
  });
}

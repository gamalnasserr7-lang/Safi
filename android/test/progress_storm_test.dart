import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:safi_app/app.dart';

/// 300 حدث تقدّم مشترك واحد: التطبيق يفضل حيّ ومابيدخلش في حلقة إعادة بناء.
///
/// ده اللي اتغيّر في 91: التقدّم بقى بيبلّغ شاشة التنزيلات بنوتيفاير بدل
/// setState على التطبيق كله. الاختبار بيثبت إن الشجرة بتستقر بعد كل الأحداث
/// (pumpAndSettle بيرجع) وإن مفيش استثناء وقت البناء.
void main() {
  testWidgets('300 حدث تقدّم: مفيش استثناء والشجرة بتستقر', (tester) async {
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
    await tester.tap(find.text('تنزيل'));
    await tester.pumpAndSettle();

    final codec = const StandardMethodCodec();
    for (var i = 1; i <= 300; i++) {
      await messenger.handlePlatformMessage(
        'safi/ytdlp/progress',
        codec.encodeSuccessEnvelope(<String, Object?>{
          'jobId': 'job-1',
          'status': 'downloading',
          'percent': i / 3,
          'speed': 1024.0 * i,
          'eta': 300 - i,
        }),
        (_) {},
      );
    }
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // لو فيه حلقة إعادة بناء، الشجرة مش هتستقر وده هيعلّق أو يرمي.
    await tester.pumpAndSettle(const Duration(milliseconds: 50));
    expect(tester.takeException(), isNull);
    expect(find.byType(Scaffold), findsWidgets);
  });
}

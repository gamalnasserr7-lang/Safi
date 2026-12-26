import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/screens/first_run_screen.dart';
import 'package:safi_app/services/storage_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('علامة أول تشغيل بتتحفظ وبتتقري', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final storage = StorageService();
    expect(await storage.isOnboardingDone(), isFalse);
    await storage.markOnboardingDone();
    expect(await storage.isOnboardingDone(), isTrue);
  });

  testWidgets('الشاشة بترجّع الجودة والحافظة اللي اتختاروا', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(390 * 2, 900 * 2);
    addTearDown(tester.view.reset);

    String? capturedQuality;
    bool? capturedClipboard;
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: FirstRunScreen(
          folders: SaveFolders.fallback,
          initialQuality: '1080p',
          initialClipboard: false,
          onFinish: ({required String quality, required bool clipboardDetection}) {
            capturedQuality = quality;
            capturedClipboard = clipboardDetection;
          },
        ),
      ),
    ));

    // الاختيار الافتراضي ظاهر
    expect(find.text('1080p'), findsOneWidget);
    expect(find.text('مقفول'), findsOneWidget);

    await tester.tap(find.text('720p'));
    await tester.tap(find.byType(Switch));
    await tester.pump();

    // الشاشة طويلة، فالزرار بيتظبط في مكانه الأول.
    await tester.ensureVisible(find.text('يلا نبدأ'));
    await tester.pump();
    await tester.tap(find.text('يلا نبدأ'));
    await tester.pump();

    expect(capturedQuality, '720p');
    expect(capturedClipboard, isTrue);
  });
}

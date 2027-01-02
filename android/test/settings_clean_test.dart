import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/build_flags.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/settings_screen.dart';
import 'package:safi_app/services/error_mapper.dart';
import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

SettingsScreen _settings() => SettingsScreen(
      folders: SaveFolders.fallback,
      wifiOnly: true,
      defaultQuality: '1080p',
      clipboardDetection: false,
      onClipboardDetection: (_) {},
      onWifiOnly: (_) {},
      onDefaultQuality: (_) {},
      onClearHistory: () {},
      engine: const EngineStatus(ok: true),
      engineVersion: '2025.11.12',
      engineUpdatedAt: DateTime(2026, 12, 20, 9, 30),
      updatingEngine: false,
      onUpdateEngine: () async {},
      appVersion: '0.1.0',
      updateStatus: UpdateCheckStatus.idle,
      updateInfo: null,
      updateError: null,
      installingUpdate: false,
      onInstallUpdate: () async {},
    );

void main() {
  setUp(() => SafiBuild.developerTools = false);

  testWidgets('الإعدادات مافيهاش كارت المساحة', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(390 * 2, 1600 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    expect(find.text('المساحة'), findsNothing);
    expect(find.textContaining('فاضي'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('الإعدادات مافيهاش الخلفية الهندسية ولا حجب المواقع', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(390 * 2, 1600 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    expect(find.text('الخلفية الهندسية'), findsNothing);
    expect(find.text('حجب المواقع غير اللائقة'), findsNothing);
    expect(find.text('المحتوى'), findsNothing);
    // اللي المستخدم محتاجه فضل مكانه.
    expect(find.text('جودة التنزيل الافتراضية'), findsOneWidget);
    expect(find.text('تنزيل على Wi-Fi فقط'), findsOneWidget);
  });

  group('رسايل الفشل', () {
    test('مساحة ناقصة بتتقال مساحة', () {
      final state = ErrorMapper.friendlyState(
        'ERROR: Postprocessing: Conversion failed! ffmpeg: No space left on device',
      );
      expect(state, FriendlyState.noSpace);
    });

    test('فشل الدمج بيفضل محايد: مفيش جملة ناقصة على الكارت', () {
      expect(
        ErrorMapper.friendlyState(
          'ERROR: Postprocessing: ffmpeg not found. Please install or provide the path using --ffmpeg-location',
        ),
        FriendlyState.neutral,
      );
      expect(
        ErrorMapper.friendlyState(
          'ERROR: Postprocessing: Conversion failed! Could not find tag for codec vp9 in stream #0',
        ),
        FriendlyState.neutral,
      );
    });
  });

  test('«صوت في الخلفية» إعداد محفوظ، مش حالة شاشة', () {
    // قفل الشاشة أو إعادة إنشاء النشاط مايجبش يرجّع العلم مقفول: القيمة
    // بقت جزء من الإعدادات المحفوظة وبتتحفظ معاها.
    const settings = AppSettings(backgroundAudio: true);
    expect(settings.backgroundAudio, isTrue);
    expect(AppSettings.fromJson(settings.toJson()).backgroundAudio, isTrue);
    expect(const AppSettings().backgroundAudio, isFalse);
    expect(
      const AppSettings().copyWith(backgroundAudio: true).backgroundAudio,
      isTrue,
    );
  });
}

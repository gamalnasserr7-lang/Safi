import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/build_flags.dart';
import 'package:safi_app/screens/settings_screen.dart';
import 'package:safi_app/services/error_mapper.dart';
import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

SettingsScreen _settings() => SettingsScreen(
      folders: SaveFolders.fallback,
      wifiOnly: true,
      defaultQuality: '1080p',
      concurrency: 1,
      onConcurrency: (_) {},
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
      onCheckUpdate: () async {},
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
    expect(find.text('الجودة الافتراضية'), findsOneWidget);
    expect(find.text('تنزيل على Wi-Fi فقط'), findsOneWidget);
  });

  group('رسايل الفشل', () {
    test('فشل الدمج بسبب مساحة ناقصة بيتقال إنه مساحة مش ffmpeg', () {
      final info = ErrorMapper.describe(
        'ERROR: Postprocessing: Conversion failed! '
        'ffmpeg: No space left on device',
      );
      expect(info.title, 'المساحة خلصت');
    });

    test('فشل الدمج الحقيقي بيتقال إنه مشكلة دمج', () {
      final info = ErrorMapper.describe(
        'ERROR: Postprocessing: ffmpeg not found. Please install or provide the path using --ffmpeg-location',
      );
      expect(info.title, 'مشكلة في الدمج');
      expect(info.message, contains('دمج'));
    });

    test('كوديك مش مسموح في mp4 بيتقال إنه مشكلة دمج', () {
      final info = ErrorMapper.describe(
        'ERROR: Postprocessing: Conversion failed! '
        'Could not find tag for codec vp9 in stream #0, codec not currently supported in container',
      );
      expect(info.title, 'مشكلة في الدمج');
    });
  });
}

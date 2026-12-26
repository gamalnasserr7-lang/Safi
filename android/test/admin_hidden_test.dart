import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/build_flags.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/settings_screen.dart';
import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/download_row.dart';

const String _rawPermissionError =
    'ConnectivityService: Neither user 10427 nor current process has android.permission.ACCESS_NETWORK_STATE.';

DownloadItem _failed() => DownloadItem(
      id: 'x',
      title: 'فيديو',
      label: '1080p · MP4',
      phase: DownloadPhase.failed,
      message: _rawPermissionError,
    );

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
  tearDown(() => SafiBuild.developerTools = false);

  test('أدوات المطوّر مقفولة في البناء اللي بيتوزّع', () {
    expect(SafiBuild.developerTools, isFalse);
  });

  testWidgets('التنزيل الفاشل مابيوريش أي سبب للمستخدم العادي', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _failed())));

    // ولا نص تقني، ولا سبب عربي، ولا خطوة، ولا نصيحة.
    expect(find.text('تفاصيل'), findsNothing);
    expect(find.text('نسخ تقرير الخطأ'), findsNothing);
    expect(find.textContaining('ACCESS_NETWORK_STATE'), findsNothing);
    expect(find.text('صلاحية ناقصة في النظام'), findsNothing);
    expect(find.textContaining('التنزيل وقف'), findsNothing);
  });

  testWidgets('التنزيل الفاشل فيه زرارين بس: إعادة المحاولة وحذف', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _failed())));

    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('حذف من القائمة'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('أدوات المطوّر لما تتفتح بترجّع السبب والتفاصيل وزرار النسخ', (tester) async {
    SafiBuild.developerTools = true;
    await tester.pumpWidget(_host(DownloadRow(item: _failed())));

    expect(find.text('تفاصيل'), findsOneWidget);
    expect(find.text('نسخ تقرير الخطأ'), findsOneWidget);
    expect(find.text('صلاحية ناقصة في النظام'), findsOneWidget);
  });

  testWidgets('الإعدادات مابتوريش الخصوصية ولا إصدار المحرك للمستخدم العادي', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(390 * 2, 1400 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    expect(find.text('الخصوصية'), findsNothing);
    expect(find.textContaining('إصدار yt-dlp'), findsNothing);
    // اللي المستخدم محتاجه لسه موجود.
    expect(find.text('تحديث المحرك'), findsOneWidget);
    expect(find.text('تحديث التطبيق'), findsOneWidget);
  });

  testWidgets('مع أدوات المطوّر الإعدادات بترجّع الخصوصية وإصدار المحرك', (tester) async {
    SafiBuild.developerTools = true;
    tester.view.devicePixelRatio = 2.0;
    tester.view.physicalSize = const Size(390 * 2, 1400 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    expect(find.text('الخصوصية'), findsOneWidget);
    expect(find.textContaining('إصدار yt-dlp'), findsOneWidget);
  });
}

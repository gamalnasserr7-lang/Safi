import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/settings_screen.dart';
import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/models/shield_settings.dart';

const UpdateInfo _info = UpdateInfo(
  versionCode: 54,
  sizeBytes: 66890000,
  downloadUrl: 'https://example.invalid/app-release.apk',
);

Widget _settings({
  required UpdateInstallStage stage,
  String? installError,
  bool installing = false,
  double? progress,
}) =>
    MaterialApp(
      home: Scaffold(
        body: SettingsScreen(
          folders: SaveFolders.fallback,
          wifiOnly: false,
          defaultQuality: '1080p',
          clipboardDetection: false,
      shield: const ShieldSettings(),
      onShield: (_) async {},
          onClipboardDetection: (_) {},
                  onWifiOnly: (_) {},
          onDefaultQuality: (_) {},
          onClearHistory: () {},
          engine: const EngineStatus(ok: true),
          engineVersion: '2026.12.12',
          engineUpdatedAt: DateTime(2026, 12, 27),
          updatingEngine: false,
          onUpdateEngine: () async {},
          appVersion: '1.0.0',
          updateStatus: UpdateCheckStatus.available,
          updateInfo: _info,
          updateError: null,
          installingUpdate: installing,
          updateProgress: progress,
          onInstallUpdate: () async {},
          installStage: stage,
          installError: installError,
          onResumeInstall: () async {},
        ),
      ),
    );

void main() {
  // الشاشة أطول من سطح الاختبار الافتراضي بعد ما اتضاف قسم الدرع،
  // فالصفوف تحت بتتبني في ListView بس لما تبان. بنكبّر السطح بدل ما نلمس
  // ترتيب الشاشة الحقيقي.
  setUp(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.physicalSize = const Size(1080, 4200);
    view.devicePixelRatio = 1.0;
  });

  tearDown(() {
    final view = TestWidgetsFlutterBinding.instance.platformDispatcher.views.first;
    view.resetPhysicalSize();
    view.resetDevicePixelRatio();
  });

  testWidgets('التنزيل بيعرض النسبة وزرار مقفول', (tester) async {
    await tester.pumpWidget(_settings(
      stage: UpdateInstallStage.downloading,
      installing: true,
      progress: 0.4,
    ));
    await tester.pump();

    expect(find.text('بينزل…'), findsOneWidget);
    expect(find.textContaining('بيتنزّل دلوقتي'), findsOneWidget);
  });

  testWidgets('الإذن الناقص بيتقال صريح ومعاه زرار للإعدادات', (tester) async {
    await tester.pumpWidget(_settings(stage: UpdateInstallStage.permission));
    await tester.pump();

    expect(find.textContaining('محتاج إذن تثبيت التطبيقات'), findsOneWidget);
    expect(find.text('افتح الإعدادات'), findsOneWidget);
    expect(find.text('تحديث الآن'), findsNothing);
  });

  testWidgets('النسخة الجاهزة بتدّي زرار تثبيت', (tester) async {
    await tester.pumpWidget(_settings(stage: UpdateInstallStage.ready));
    await tester.pump();

    expect(find.text('النسخة جاهزة للتثبيت.'), findsOneWidget);
    expect(find.text('تثبيت'), findsOneWidget);
  });

  testWidgets('الفشل بيقول السبب ويسيب زرار تثبيت للنسخة المحفوظة', (tester) async {
    await tester.pumpWidget(_settings(
      stage: UpdateInstallStage.failed,
      installError: 'أندرويد رفض التثبيت. شيل الحظر من الإعدادات.',
    ));
    await tester.pump();

    expect(find.text('أندرويد رفض التثبيت. شيل الحظر من الإعدادات.'), findsOneWidget);
    expect(find.text('تثبيت'), findsOneWidget);
    expect(find.text('تحديث الآن'), findsNothing);
  });
}

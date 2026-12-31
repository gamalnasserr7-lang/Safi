import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/build_flags.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/settings_screen.dart';
import 'package:safi_app/widgets/credit_banner.dart';
import 'package:safi_app/services/update_service.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/download_row.dart';
import 'package:safi_app/models/shield_settings.dart';

const String _rawPermissionError =
    'ConnectivityService: Neither user 10427 nor current process has android.permission.ACCESS_NETWORK_STATE.';

DownloadItem _failed() => DownloadItem(
      id: 'x',
      title: 'فيديو',
      label: '1080p · MP4',
      phase: DownloadPhase.failed,
      message: _rawPermissionError,
      // الرابط محفوظ: من غيره «إعادة المحاولة» مش بتتزرّ.
      url: 'https://youtu.be/nq6kaMYdJhQ',
    );

Widget _host(Widget child) => MaterialApp(home: Scaffold(body: child));

SettingsScreen _settings() => SettingsScreen(
      folders: SaveFolders.fallback,
      wifiOnly: true,
      defaultQuality: '1080p',
      clipboardDetection: false,
      shield: const ShieldSettings(),
      onShield: (_) async {},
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
  tearDown(() => SafiBuild.developerTools = false);

  test('أدوات المطوّر مقفولة في البناء اللي بيتوزّع', () {
    expect(SafiBuild.developerTools, isFalse);
  });

  testWidgets('فشل تقني مالوش حالة حقيقية بيسيب الكارت محايد', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _failed())));

    // مفيش جملة ضعيفة على الكارت: لا سبب تقني، ولا «جرّب تاني».
    expect(find.text('مش قادر أنزّل دلوقتي، جرّب تاني'), findsNothing);
    expect(find.textContaining('جرّب تاني'), findsNothing);
    expect(find.text('صلاحية ناقصة في النظام'), findsNothing);
    expect(find.text('تفاصيل'), findsNothing);
    expect(find.textContaining('ACCESS_NETWORK_STATE'), findsNothing);
    expect(find.textContaining('ConnectivityService'), findsNothing);
    // والحالة بتتقال بصدق: متوقف.
    expect(find.text('متوقف'), findsOneWidget);
  });

  testWidgets('الحالات التلاتة الحقيقية بتظهر على الكارت', (tester) async {
    await tester.pumpWidget(
      _host(
        Column(
          children: [
            DownloadRow(
              item: DownloadItem(
                id: 'n',
                title: 'فيديو',
                label: '1080p',
                phase: DownloadPhase.failed,
                message: 'ERROR: <urlopen error [Errno -2] Name or service not known>',
              ),
            ),
            DownloadRow(
              item: DownloadItem(
                id: 's',
                title: 'فيديو',
                label: '1080p',
                phase: DownloadPhase.failed,
                message: 'OSError: [Errno 28] No space left on device',
              ),
            ),
            DownloadRow(
              item: DownloadItem(
                id: 'v',
                title: 'فيديو',
                label: '1080p',
                phase: DownloadPhase.failed,
                message: 'ERROR: [youtube] abc: Private video. Sign in if you have been granted access',
              ),
            ),
          ],
        ),
      ),
    );

    expect(find.text('مفيش نت'), findsOneWidget);
    expect(find.text('مفيش مساحة'), findsOneWidget);
    expect(find.text('الفيديو مش متاح'), findsOneWidget);
  });

  testWidgets('صف فاشل بلا رابط محفوظ: مفيش زرار إعادة محاولة', (tester) async {
    // زرار بيدوس ومابيعملش حاجة أسوأ من مفيش زرار.
    await tester.pumpWidget(_host(DownloadRow(
      item: DownloadItem(
        id: 'n',
        title: 'فيديو',
        label: '1080p',
        phase: DownloadPhase.failed,
        message: 'ERROR: whatever',
      ),
      onRetry: () {},
    )));

    expect(find.text('إعادة المحاولة'), findsNothing);
    expect(find.text('حذف من القائمة'), findsOneWidget);
  });

  testWidgets('التنزيل الفاشل فيه زرارين: حذف أساسي وإعادة محاولة صغيرة', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _failed(), onRetry: () {})));

    expect(find.text('إعادة المحاولة'), findsOneWidget);
    expect(find.text('حذف من القائمة'), findsOneWidget);
    expect(find.byType(TextButton), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('حتى مع أدوات المطوّر الكارت مابيوريش تفاصيل تقنية', (tester) async {
    // التفاصيل انتقلت لصفحة الأدمن، فالكارت بيفضل ودّي في كل الأحوال.
    SafiBuild.developerTools = true;
    await tester.pumpWidget(_host(DownloadRow(item: _failed())));

    expect(find.textContaining('جرّب تاني'), findsNothing);
    expect(find.text('تفاصيل'), findsNothing);
    expect(find.text('نسخ تقرير الخطأ'), findsNothing);
    expect(find.textContaining('ConnectivityService'), findsNothing);
  });

  testWidgets('انقطاع النت بيسيب الصف مستني مش فاشل', (tester) async {
    final item = DownloadItem(
      id: 'w',
      title: 'فيديو',
      label: '1080p',
      phase: DownloadPhase.running,
      percent: 42,
    )..waitingNetwork = true;
    await tester.pumpWidget(_host(DownloadRow(item: item)));

    expect(find.text('مستني الشبكة…'), findsOneWidget);
    // مش حالة فشل: مفيش شيب «فشل» ولا «متوقف».
    expect(find.text('فشل'), findsNothing);
    expect(find.text('متوقف'), findsNothing);
  });

  testWidgets('مفيش أي مدخل لصفحة الأدمن في الإعدادات', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    // أطول من الأول: قسم «درع صافي» بقى فوق التوقيع.
    tester.view.physicalSize = const Size(390 * 2, 2600 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    // الباب سبع دوسات على سطر الإصدار، مش زرار ظاهر.
    expect(find.textContaining('أدمن'), findsNothing);
    expect(find.text('الأدمن'), findsNothing);
  });

  testWidgets('الإعدادات بتوري الخصوصية للمستخدم العادي، وإصدار المحرك لأ', (tester) async {
    tester.view.devicePixelRatio = 2.0;
    // أطول من الأول: قسم «درع صافي» بقى فوق التوقيع.
    tester.view.physicalSize = const Size(390 * 2, 2600 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    // سطر المصمم في آخر الشاشة، وإصدار المحرك لسه للمطوّر.
    // التوقيع بقى صورة واحدة فيها «Made by» والاسم، فمفيش نص نتوقعه.
    expect(find.byKey(CreditBanner.bannerKey), findsOneWidget);
    expect(find.text('Made by'), findsNothing);
    expect(find.text('Gamal Nasser Gamal'), findsNothing);
    expect(find.textContaining('إصدار yt-dlp'), findsNothing);
    // اللي المستخدم محتاجه لسه موجود.
    expect(find.text('تحديث المحرك'), findsOneWidget);
    expect(find.text('تحديث التطبيق'), findsOneWidget);
  });

  testWidgets('مع أدوات المطوّر إصدار المحرك بيظهر كمان', (tester) async {
    SafiBuild.developerTools = true;
    tester.view.devicePixelRatio = 2.0;
    // أطول من الأول: قسم «درع صافي» بقى فوق التوقيع.
    tester.view.physicalSize = const Size(390 * 2, 2600 * 2);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_host(_settings()));
    await tester.pump();

    // التوقيع صورة، زي الحالة العادية.
    expect(find.byKey(CreditBanner.bannerKey), findsOneWidget);
    expect(find.textContaining('إصدار yt-dlp'), findsOneWidget);
  });
}

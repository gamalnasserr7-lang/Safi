import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/home_screen.dart';
import 'package:safi_app/services/browser_policy.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/browser_chrome.dart';

/// بتحط الهيكل في شجرة RTL زي التطبيق، والـWebView مكانه حاجة بسيطة.
Future<void> _pumpChrome(
  WidgetTester tester, {
  required bool loading,
  required bool failed,
  required bool canGoBack,
  bool firstLoad = false,
  VoidCallback? onBack,
  VoidCallback? onReload,
  VoidCallback? onOpenExternal,
  VoidCallback? onClose,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: BrowserChrome(
            surface: const ColoredBox(color: Color(0xFF101010), child: Text('الصفحة')),
            loading: loading,
            failed: failed,
            firstLoad: firstLoad,
            canGoBack: canGoBack,
            onBack: onBack ?? () {},
            onReload: onReload ?? () {},
            onOpenExternal: onOpenExternal ?? () {},
            onClose: onClose ?? () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  group('هيكل المتصفح', () {
    testWidgets('الصفحة ظاهرة والشريط فوقها', (tester) async {
      await _pumpChrome(tester, loading: false, failed: false, canGoBack: false);

      expect(find.text('الصفحة'), findsOneWidget);
      expect(find.text('يوتيوب'), findsOneWidget);
      expect(find.text(BrowserPolicy.failureLine), findsNothing);
      expect(find.byTooltip('رجوع'), findsNothing);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      // صفحة فتحت: مفيش أي زرار بيطلّع المستخدم لمتصفح تاني.
      expect(find.text('افتح في المتصفح'), findsNothing);
      expect(find.byTooltip('افتح في المتصفح'), findsNothing);
    });

    testWidgets('سطر تحميل رفيع وهو بيفتح', (tester) async {
      await _pumpChrome(tester, loading: true, failed: false, canGoBack: false);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('أول فتح: دوّارة وسطر بيفتح فوق الصفحة السودة', (tester) async {
      await _pumpChrome(
        tester,
        loading: true,
        failed: false,
        canGoBack: false,
        firstLoad: true,
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text('بيفتح…'), findsOneWidget);
      expect(find.text('الصفحة'), findsOneWidget);
    });

    testWidgets('الرجوع بيبان بس لما يكون فيه صفحة قبلها', (tester) async {
      var backs = 0;
      await _pumpChrome(
        tester,
        loading: false,
        failed: false,
        canGoBack: true,
        onBack: () => backs++,
      );
      await tester.tap(find.byTooltip('رجوع'));
      expect(backs, 1);
    });

    testWidgets('الصفحة مفتحتش: جملة واحدة وزرار المتصفح', (tester) async {
      var opened = 0;
      await _pumpChrome(
        tester,
        loading: false,
        failed: true,
        canGoBack: false,
        onOpenExternal: () => opened++,
      );

      expect(find.text(BrowserPolicy.failureLine), findsOneWidget);
      expect(find.text('الصفحة'), findsNothing);

      await tester.tap(find.text('افتح في المتصفح'));
      expect(opened, 1);
    });

    testWidgets('تحديث وإغلاق بيرجعوا للشاشة', (tester) async {
      var reloads = 0;
      var closes = 0;
      await _pumpChrome(
        tester,
        loading: false,
        failed: false,
        canGoBack: false,
        onReload: () => reloads++,
        onClose: () => closes++,
      );

      await tester.tap(find.byTooltip('تحديث'));
      await tester.tap(find.byTooltip('إغلاق'));
      expect(reloads, 1);
      expect(closes, 1);
    });
  });

  testWidgets('«المزيد» في الرئيسية بيفتح المتصفح الداخلي', (tester) async {
    var browser = 0;
    var settings = 0;
    var youtubeTab = 0;
    var openedSite = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomeScreen(
              clipboardOffer: null,
              onUseClipboard: () {},
              onDismissClipboard: () {},
              media: null,
              probing: false,
              error: null,
              onUrlChanged: (_) {},
              onFetch: (_) {},
              onStartDownload: (_, _, _, {embedSubtitle = false, hardSubtitle = false}) {},
              folder: 'Download/Safi',
              folders: SaveFolders.fallback,
              onFolderTap: () {},
              onOpenDownloads: () {},
              isDemo: false,
              onOpenSite: (url) => openedSite = url,
              onAudioMode: () {},
              onOpenBrowser: () => browser++,
              onSearch: () {},
              onYoutubeTab: () => youtubeTab++,
              searching: false,
              searchResults: const [],
              onPickResult: (_) {},
              onDownloadResult: (_) {},
              onLoadMore: () {},
              onOpenYoutube: () {},
              onOpenSettings: () => settings++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();

    // شريحة «المزيد» فوق (شرائح الإجراءات) بتفتح المتصفح.
    await tester.tap(find.text('المزيد').first);
    await tester.pump();
    expect(browser, 1);
    expect(settings, 0);

    // تبويب يوتيوب بيفتح بحث صافي: مفيش أي رابط يوتيوب بيتبعت للمتصفح.
    await tester.tap(find.text('YouTube').first);
    await tester.pump();
    expect(youtubeTab, 1);
    expect(openedSite, isEmpty);
    expect(browser, 1);
  });
}

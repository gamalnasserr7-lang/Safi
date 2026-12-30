import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/screens/home_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';

Widget _home({String? offer, VoidCallback? onUse, VoidCallback? onDismiss}) {
  return MaterialApp(
    theme: buildTheme(),
    home: Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: const Color(0xFF0B0C0E),
        body: HomeScreen(
        clipboardOffer: offer,
        onUseClipboard: onUse ?? () {},
        onDismissClipboard: onDismiss ?? () {},
        media: null,
        probing: false,
        error: null,
        onUrlChanged: (_) {},
        onFetch: (_) {},
        onStartDownload: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false}) {},
        folder: 'Movies/Safi',
        folders: SaveFolders.fallback,
        onFolderTap: () {},
        onOpenDownloads: () {},
        isDemo: false,
        onOpenSite: (_) {},
        onAudioMode: () {},
        onOpenBrowser: () {},
        onSearch: () {},
        onYoutubeTab: () {},
        searching: false,
        searchResults: const [],
        onPickResult: (_) {},
        onDownloadResult: (_) {},
        onLoadMore: () {},
        onOpenYoutube: () {},
        ),
      ),
    ),
  );
}

const _link = 'https://www.youtube.com/watch?v=erjMgola4fQ';

void main() {
  testWidgets('الشريط قاعد فوق خانة البحث بالظبط', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_home(offer: _link));
    await tester.pumpAndSettle();

    final banner = find.text(_link);
    expect(banner, findsOneWidget);
    expect(find.text('استخدمه'), findsOneWidget);

    // كارت «الصق رابط للبدء» مابيظهرش مع الشريط: نفس الكلام مرتين.
    expect(find.text('الصق رابط للبدء'), findsNothing);

    final bannerBox = tester.getRect(find.text('استخدمه'));
    final fieldBox = tester.getRect(find.text('الصق رابط أو ابحث'));
    expect(bannerBox.bottom, lessThan(fieldBox.top),
        reason: 'الشريط فوق خانة البحث، مش في وسط الصفحة');
    // وقريب منها: مش في نص الصفحة التاني.
    expect(fieldBox.top - bannerBox.bottom, lessThan(40));
  });

  testWidgets('✕ بيقفل الشريط، و«استخدمه» بياخد الرابط', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    var dismissed = 0;
    var used = 0;
    await tester.pumpWidget(_home(
      offer: _link,
      onUse: () => used++,
      onDismiss: () => dismissed++,
    ));
    await tester.pumpAndSettle();

    await tester.tap(find.byIcon(Icons.close_rounded));
    await tester.pumpAndSettle();
    expect(dismissed, 1);

    await tester.tap(find.text('استخدمه'));
    await tester.pumpAndSettle();
    expect(used, 1);
  });

  testWidgets('مفيش شريط لما الحافظة مافيهاش رابط', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_home());
    await tester.pumpAndSettle();
    expect(find.text('استخدمه'), findsNothing);
    expect(find.text(_link), findsNothing);
    // ومن غير رابط، الكارت التمهيدي رجع مكانه.
    expect(find.text('الصق رابط للبدء'), findsOneWidget);
  });
}

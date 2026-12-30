import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/home_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// حالات البحث الثلاث اللي المستخدم بيشوفها: بيدوّر، مفيش نتايج، وفشل.
/// كل واحدة ليها شكلها، ومفيش واحدة بتسيب الشاشة فاضية من غير كلام.
Future<void> _pump(
  WidgetTester tester, {
  bool searching = false,
  List<SearchResult> results = const <SearchResult>[],
  String query = '',
  String? error,
}) async {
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
            error: error,
            onUrlChanged: (_) {},
            onFetch: (_) {},
            onStartDownload: (_, _, _, {embedSubtitle = false, hardSubtitle = false}) {},
            folder: 'Safi',
            folders: SaveFolders.fallback,
            onFolderTap: () {},
            onOpenDownloads: () {},
            isDemo: false,
            onOpenSite: (_) {},
            onAudioMode: () {},
            onOpenBrowser: () {},
            onSearch: () {},
            onYoutubeTab: () {},
            searching: searching,
            searchResults: results,
            searchQuery: query,
            onPickResult: (_) {},
            onDownloadResult: (_) {},
            onLoadMore: () {},
            onOpenYoutube: () {},
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('وهو بيدوّر: كلمة واحدة ودايرة، مفيش رسالة «مفيش نتايج»', (tester) async {
    await _pump(tester, searching: true, query: 'قهوة');
    expect(find.text('بيدوّر…'), findsOneWidget);
    expect(find.textContaining('مفيش نتايج'), findsNothing);
  });

  testWidgets('بحث خلص ومفيش نتايج: سطر واضح بكلمة البحث', (tester) async {
    await _pump(tester, query: 'قهوة');
    expect(find.textContaining('مفيش نتايج'), findsOneWidget);
    expect(find.textContaining('قهوة'), findsWidgets);
  });

  testWidgets('لسه مابحثناش: مفيش سطر «مفيش نتايج»', (tester) async {
    await _pump(tester);
    expect(find.textContaining('مفيش نتايج'), findsNothing);
  });

  testWidgets('فشل البحث: سبب واحد مفهوم، ومفيش سطر «مفيش نتايج» فوقه', (tester) async {
    await _pump(tester, query: 'قهوة', error: 'مفيش نت. اتأكد من الاتصال وجرّب تاني.');
    expect(find.textContaining('مفيش نت'), findsOneWidget);
    expect(find.textContaining('مفيش نتايج'), findsNothing);
  });
}

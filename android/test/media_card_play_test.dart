import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/home_screen.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/media_card.dart';

/// كارت الفيديو: الصورة وعلامة التشغيل بيشغّلوا على طول، وزرار
/// «اختر الجودة» بيفضل بيفتح الشيت.
MediaInfo _media({String title = 'طريقة عمل القهوة', String source = 'youtube'}) => MediaInfo(
      title: title,
      uploader: 'قناة',
      source: source,
      durationSeconds: 31,
      formats: const <FormatOption>[
        FormatOption(id: '22', label: '720p', sub: 'MP4', kind: FormatKind.video, height: 720, formatId: '22'),
      ],
    );

void main() {
  testWidgets('الدوسة على الصورة بتشغّل على طول من غير شيت', (tester) async {
    var plays = 0;
    var sheets = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(children: <Widget>[
              MediaCard(
                media: _media(),
                onChooseQuality: () => sheets++,
                onOpenDownloads: () {},
                onPlay: () => plays++,
              ),
            ]),
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(plays, 1);
    expect(sheets, 0);

    // وزرار الجودة بيفتح الشيت زي ما كان.
    await tester.tap(find.text('اختر الجودة'));
    await tester.pump();
    expect(sheets, 1);
    expect(plays, 1);
  });

  testWidgets('من غير onPlay مفيش علامة تشغيل أصلًا', (tester) async {
    // زرار مايعملش حاجة أسوأ من مفيش زرار: الكارت من غير مسار تشغيل
    // مايعرضش علامة تشغيل خالص.
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(children: <Widget>[
              MediaCard(media: _media(), onChooseQuality: () {}, onOpenDownloads: () {}),
            ]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow_rounded), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الرئيسية بتوصّل علامة التشغيل بمسار التشغيل فعلًا', (tester) async {
    // الباج اللي على الجهاز: الكارت بيعرض العلامة، والرئيسية مش موصّلة
    // النداء، فالدوسة مابتعملش أي حاجة. الاختبار ده بيمشي على الرئيسية
    // نفسها مش على الكارت لوحده.
    var plays = 0;
    final focus = FocusNode();
    addTearDown(focus.dispose);
    tester.view.physicalSize = const Size(420, 900);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: HomeScreen(
              clipboardOffer: null,
              onUseClipboard: () {},
              onDismissClipboard: () {},
              media: _media(),
              probing: false,
              error: null,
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
              searchFocus: focus,
              searching: false,
              searchResults: const <SearchResult>[],
              onPickResult: (_) {},
              onDownloadResult: (_) {},
              onLoadMore: () {},
              onOpenYoutube: () {},
              onPlayMedia: () => plays++,
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.play_arrow_rounded), findsOneWidget);
    await tester.tap(find.byIcon(Icons.play_arrow_rounded));
    await tester.pump();
    expect(plays, 1);
  });

  testWidgets('العنوان اللي بيتعرض نضيف حتى لو الكارت اتبني بعنوان ممسوح', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: ListView(children: <Widget>[
              MediaCard(
                media: _media(title: 'فيديو من فيسبوك', source: 'facebook'),
                onChooseQuality: () {},
                onOpenDownloads: () {},
              ),
            ]),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('فيديو من فيسبوك'), findsOneWidget);
  });
}

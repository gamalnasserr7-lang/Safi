import 'dart:io';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/format_utils.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/download_row.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo _media({bool withSubtitles = true}) => MediaInfo(
      title: 'فيديو تجربة',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 125,
      formats: const <FormatOption>[
        FormatOption(id: 'a', label: '720p', sub: 'MP4', kind: FormatKind.video, height: 720, formatId: '22'),
      ],
      subtitles: withSubtitles
          ? const <SubtitleTrack>[
              SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://example.com/ar.vtt'),
              SubtitleTrack(code: 'en', name: 'English', auto: true, url: 'https://example.com/en.vtt'),
            ]
          : const <SubtitleTrack>[],
    );

void main() {
  group('اسم ملف الترجمة', () {
    test('الاسم واللغة والامتداد', () {
      expect(subtitleFileName('فيديو تجربة', 'ar'), 'فيديو تجربة.ar.srt');
    });

    test('أي حرف يقدر يخرج الملف بره المجلد بيتشال', () {
      final name = subtitleFileName('a/b\\c:d*e?f"g<h>i|j', 'ar');
      expect(name.contains('/'), isFalse);
      expect(name.contains('\\'), isFalse);
      expect(name.contains(':'), isFalse);
      expect(name.endsWith('.ar.srt'), isTrue);
    });

    test('عنوان فاضي أو لغة غريبة', () {
      expect(subtitleFileName('   ', 'ar'), 'safi.ar.srt');
      expect(subtitleFileName('x', ''), 'x.srt');
      expect(subtitleFileName('x', 'a b!'), 'x.ab.srt');
    });
  });

  test('الترجمة المختارة بتتحفظ مع العنصر وبترجع زي ما هي', () {
    final item = DownloadItem(
      id: 'x',
      title: 'فيديو',
      label: '720p · MP4',
      phase: DownloadPhase.done,
      subtitle: const SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://example.com/ar.vtt'),
      subtitlePath: 'Movies/Safi/فيديو.ar.vtt',
    );
    final restored = DownloadItem.fromJson(item.toJson());
    expect(restored.subtitle?.code, 'ar');
    expect(restored.subtitle?.url, 'https://example.com/ar.vtt');
    expect(restored.subtitlePath, 'Movies/Safi/فيديو.ar.vtt');
  });

  test('عنصر من غير ترجمة بيرجع من غير ترجمة', () {
    final restored = DownloadItem.fromJson(
      DownloadItem(id: 'y', title: 't', label: 'l', phase: DownloadPhase.done).toJson(),
    );
    expect(restored.subtitle, isNull);
    expect(restored.subtitlePath, isNull);
  });

  testWidgets('شيت الجودة فيه صف ترجمة بيعرض اللغات اللي في نفس الاستخراج', (tester) async {
    SubtitleTrack? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _media(),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) => chosen = subtitle,
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pumpAndSettle();

    // المفتاح في صف الشيت، مقفول، ومفيش لغات قبل ما يفتح.
    expect(find.text('عاوز الفيديو مترجم؟'), findsOneWidget);
    expect(find.text('العربية'), findsNothing);

    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pumpAndSettle();
    expect(find.text('العربية'), findsOneWidget);
    // أسماء اللغات بتتكتب بالعربي في الواجهة العربية.
    // الاسم والوسم عنصرين منفصلين: كل واحد باتجاهه.
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(find.text('تلقائية'), findsOneWidget);

    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();

    await tester.tap(find.textContaining('تنزيل · '));
    await tester.pumpAndSettle();
    expect(chosen?.code, 'ar');
  });

  testWidgets('فيديو من غير ترجمة: الصف موجود وبيقول الحقيقة', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _media(withSubtitles: false),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pumpAndSettle();
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsOneWidget);
  });

  test('الترجمات المتاحة بتتحفظ مع العنصر عشان تتنزّل بعدين', () {
    final item = DownloadItem(
      id: 'z',
      title: 'فيديو',
      label: '720p · MP4',
      phase: DownloadPhase.done,
      subtitleTracks: const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://example.com/ar.vtt'),
        SubtitleTrack(code: 'en', name: 'English', auto: true, url: 'https://example.com/en.vtt'),
      ],
    );
    final restored = DownloadItem.fromJson(item.toJson());
    expect(restored.subtitleTracks.length, 2);
    expect(restored.subtitleTracks.first.code, 'ar');
    expect(restored.subtitleTracks.last.auto, isTrue);
  });

  testWidgets('زرار الترجمة بيظهر لملف نزل وليه لغات، وبيختفي بعد ما تتحفظ', (tester) async {
    DownloadItem make({String? path, List<SubtitleTrack> tracks = const <SubtitleTrack>[]}) =>
        DownloadItem(
          id: 'r',
          title: 'فيديو',
          label: '720p · MP4',
          phase: DownloadPhase.done,
          savedPath: 'Movies/Safi/v.mp4',
          subtitlePath: path,
          subtitleTracks: tracks,
        );
    const track = SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://example.com/ar.vtt');

    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: [
            DownloadRow(item: make(tracks: const [track]), onSubtitle: () {}),
          ]),
        ),
      ),
    ));
    await tester.pump();
    // جلب الترجمة بقى في قائمة ⋮.
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('ترجمة'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    // الملف لازم يكون موجود فعلًا: الصف مابقاش بيصدّق المسار لوحده.
    final dir = Directory.systemTemp.createTempSync('safi-sub');
    addTearDown(() => dir.deleteSync(recursive: true));
    final saved = File('${dir.path}/v.ar.srt')..writeAsStringSync('1\n');
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: [
            DownloadRow(item: make(path: saved.path, tracks: const [track]), onSubtitle: () {}),
          ]),
        ),
      ),
    ));
    await tester.pump();
    // الصف المنزّل مالوش شيب ترجمة: الترجمة المحفوظة بتتعرض من ⋮، والصف
    // بيفضل سطر معلومات واحد.
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('ترجمة'), findsNothing);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();

    // ومسار من غير ملف: الزرار يرجع.
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: [
            DownloadRow(item: make(path: 'Movies/Safi/v.ar.vtt', tracks: const [track]), onSubtitle: () {}),
          ]),
        ),
      ),
    ));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('ترجمة'), findsOneWidget);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
  });

  testWidgets('صف منزّل: فتح جوّه التطبيق، ومكان الملف بصراحة', (tester) async {
    var openedInside = 0;

    DownloadItem make(String path) => DownloadItem(
          id: 'o',
          title: 'فيديو',
          label: '1080p · MP4',
          phase: DownloadPhase.done,
          percent: 100,
          height: 1080,
          kind: FormatKind.video,
          savedPath: path,
        );

    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: [
            DownloadRow(
              item: make('/storage/emulated/0/Movies/Safi/v.mp4'),
              onOpen: () => openedInside++,
              onRemove: () {},
            ),
          ]),
        ),
      ),
    ));
    await tester.pump();

    // الصف المنزّل بيفتح بالدوس على العنوان نفسه، مفيش زرار «فتح».
    expect(find.text('فتح'), findsNothing);
    expect(find.text('مشغّل تاني'), findsNothing);

    await tester.tap(find.text('فيديو'));
    await tester.pump();
    expect(openedInside, 1);

    // ملف في مساحة التطبيق: الصف بيقولها بدل ما يدّعي إنه في المجلد.
    await tester.pumpWidget(MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(children: [
            DownloadRow(
              item: make('/data/user/0/com.safi.safi_app/files/Movies/Safi/v.mp4'),
              onOpen: () {},
              onRemove: () {},
            ),
          ]),
        ),
      ),
    ));
    await tester.pump();
    // الصف المنزّل مابيقولش مكان الملف في سطر: المكان بقى في ⋮ «التفاصيل».
    expect(find.textContaining('محفوظ جوّه التطبيق'), findsNothing);
  });
}

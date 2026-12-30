import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// زرار التشغيل في الشيت: بيفتح اللي بيتشغّل فعلًا على طول.
///
/// يوتيوب بيبعت ملف واحد فيه صورة وصوت عند 360 بس (itag 18). فوق كده
/// الستريمات منفصلة، فمفيش حاجة تتشغّل من غير تنزيل. الزرار لازم يفتح
/// الستريم الوحيد اللي فيه صوت بدل ما يفتح فيديو صامت أو مايعملش حاجة.
void main() {
  MediaInfo media() => const MediaInfo(
        title: 'فيديو',
        uploader: 'قناة',
        source: 'youtube',
        durationSeconds: 60,
        formats: <FormatOption>[
          FormatOption(
            id: '137',
            label: '1080p',
            sub: 'MP4',
            kind: FormatKind.video,
            height: 1080,
            playUrl: 'https://v.example/1080',
          ),
          FormatOption(
            id: '136',
            label: '720p',
            sub: 'MP4',
            kind: FormatKind.video,
            height: 720,
            playUrl: 'https://v.example/720',
          ),
          FormatOption(
            id: '18',
            label: '360p',
            sub: 'MP4',
            kind: FormatKind.video,
            height: 360,
            hasAudio: true,
            playUrl: 'https://v.example/360',
          ),
          FormatOption(
            id: '140',
            label: 'صوت 128',
            sub: 'M4A',
            kind: FormatKind.audio,
            sizeBytes: 900000,
            playUrl: 'https://a.example/a',
          ),
        ],
      );

  Future<List<String>> open(WidgetTester tester) async {
    final played = <String>[];
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: media(),
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    onStart: (
                      option,
                      extras,
                      subtitle, {
                      embedSubtitle = false,
                      hardSubtitle = false,
                    }) {},
                    onPlayDirect: (url, label) async => played.add(url),
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    return played;
  }

  // زرار التشغيل جوه صف الجودة، مش أيقونة العنوان اللي فوق.
  Finder playIn(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
        matching: find.byIcon(Icons.play_arrow_rounded),
      );

  testWidgets('كل صف ليه زرار تشغيل', (tester) async {
    await open(tester);
    // تلات صفوف فيديو (1080 و720 و360) وكلهم ليهم زرار.
    expect(playIn('1080p'), findsOneWidget);
    expect(playIn('720p'), findsOneWidget);
    expect(playIn('360p'), findsOneWidget);
  });

  testWidgets('الدوس على تشغيل صف 1080 بيفتح الستريم اللي فيه صوت', (tester) async {
    final played = await open(tester);
    await tester.tap(playIn('1080p'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(played, <String>['https://v.example/360']);
  });

  testWidgets('مفيش ستريم فيه صوت: مفيش زرار تشغيل', (tester) async {
    tester.view.physicalSize = const Size(390, 1200);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: Builder(
              builder: (context) => Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: const MediaInfo(
                      title: 'فيديو',
                      uploader: 'قناة',
                      source: 'youtube',
                      durationSeconds: 60,
                      formats: <FormatOption>[
                        FormatOption(
                          id: '137',
                          label: '1080p',
                          sub: 'MP4',
                          kind: FormatKind.video,
                          height: 1080,
                          playUrl: 'https://v.example/1080',
                        ),
                        FormatOption(
                          id: '140',
                          label: 'صوت 128',
                          sub: 'M4A',
                          kind: FormatKind.audio,
                          sizeBytes: 900000,
                          playUrl: 'https://a.example/a',
                        ),
                      ],
                    ),
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    onStart: (
                      option,
                      extras,
                      subtitle, {
                      embedSubtitle = false,
                      hardSubtitle = false,
                    }) {},
                    onPlayDirect: (url, label) async {},
                  ),
                  child: const Text('افتح'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // صف 1080 موجود، ومفيش ستريم فيه صوت يتشغّل، فمفيش زرار جوه الصف.
    expect(playIn('1080p'), findsNothing);
  });
}

import 'package:material_ui/material_ui.dart';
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
                      transcript = true,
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
    // الشيت بيفتح على الكروت؛ الصفوف بتظهر بعد اختيار النوع.
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 300));
    return played;
  }

  // صف الجودة بقى اختيار بس: مفيش زرار تشغيل جواه، والتشغيل من الزرار
  // الواحد اللي فوق الشيت.
  Finder playIn(String label) => find.descendant(
        of: find.ancestor(of: find.text(label), matching: find.byType(Row)).first,
        matching: find.byIcon(Icons.play_arrow_rounded),
      );

  testWidgets('صفوف الجودة مافيهاش زرار تشغيل', (tester) async {
    await open(tester);
    expect(playIn('1080p'), findsNothing);
    expect(playIn('720p'), findsNothing);
    expect(playIn('360p'), findsNothing);
  });

  testWidgets('الدوس على الصف بيختاره (علامة صح) ومابيشغّلش', (tester) async {
    final played = await open(tester);
    await tester.tap(find.text('720p'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // التشغيل مااتناداش من الصف: الدوس اختيار بس.
    expect(played, isEmpty);
  });
}

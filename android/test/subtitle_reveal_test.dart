import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// «الترجمة جوّه الفيديو» مش معروضة: دمجها محتاج ffmpeg حقيقي، والاختيار
/// اللي مش بينفّذ أسوأ من مفيش اختيار.
void main() {
  testWidgets('بعد اختيار اللغة، مفيش اختيار «جوّه الفيديو» في الشيت', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const media = MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 60,
      formats: <FormatOption>[
        FormatOption(
            id: '1080',
            label: '1080p',
            sub: 'فيديو وصوت',
            kind: FormatKind.video,
            height: 1080,
            formatId: '137'),
      ],
      subtitles: <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://x/ar'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://x/en'),
      ],
    );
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
                    media: media,
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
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
    await tester.pumpAndSettle();
    // الشيت بيوري الكروت التلاتة الأول: وضع الفيديو لازم يتختار قبل
    // ما مفتاح الترجمة يبان.
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // يختار اللغة: اللغة بتتحدد، ومفيش صف «جنب/جوّه» على الشاشة.
    await tester.ensureVisible(find.text('الإنجليزية').first);
    await tester.pump();
    await tester.tap(find.text('الإنجليزية').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('جوّه الفيديو'), findsNothing);
    expect(find.text('ملف جنب الفيديو'), findsNothing);
    // الشيت لسه شغّال والاختيار اتحفظ.
    expect(find.text('الإنجليزية').first, findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
  });
}

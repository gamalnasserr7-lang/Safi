import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// الاختيار الافتراضي في شيت التنزيل: صف فيديو.
///
/// الشيت بيفتح على العنوان والفحص لسه شغّال، وساعتها مفيش جودات. الاختيار
/// كان بيتقفل بدري، والفيديو فاضي، فبيقع على الصوت، وأول ما صفوف الفيديو
/// توصل بيفضل على تاب الصوت. الاختبارات دي بتقفل الباب ده.
void main() {
  MediaInfo meta() => const MediaInfo(
        title: 'فيديو',
        uploader: 'قناة',
        source: 'youtube',
        durationSeconds: 60,
      );

  MediaInfo withRows() => const MediaInfo(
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
            id: '140',
            label: 'صوت 128',
            sub: 'M4A',
            kind: FormatKind.audio,
            sizeBytes: 900000,
            playUrl: 'https://a.example/a',
          ),
        ],
      );

  Future<void> open(
    WidgetTester tester, {
    required MediaInfo media,
    required bool loading,
    ValueNotifier<MediaInfo?>? notifier,
    bool preferAudio = false,
  }) async {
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
                    media: media,
                    folder: 'Safi',
                    folders: SaveFolders.fallback,
                    loading: loading,
                    preferAudio: preferAudio,
                    mediaNotifier: notifier,
                    onStart: (
                      option,
                      extras,
                      subtitle, {
                      embedSubtitle = false,
                      hardSubtitle = false,
                      transcript = true,
                    }) {},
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
    // المدخل بقى تلات كروت: بنختار الفيديو (أو الصوت لو الشيت اتفتح عليه).
    final card = preferAudio
        ? const ValueKey<String>('mode-card-audio')
        : const ValueKey<String>('mode-card-video');
    await tester.tap(find.byKey(card));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
  }

  testWidgets('الجودات موجودة والشيت بيفتح: المختار صف فيديو', (tester) async {
    await open(tester, media: withRows(), loading: false);
    expect(find.textContaining('تنزيل · 1080p'), findsOneWidget);
    expect(find.textContaining('تنزيل · صوت'), findsNothing);
  });

  testWidgets('الشيت فتح قبل الجودات: أول ما توصل بيتحدد فيديو', (tester) async {
    final notifier = ValueNotifier<MediaInfo?>(meta());
    addTearDown(notifier.dispose);
    await open(tester, media: meta(), loading: true, notifier: notifier);
    // لسه مفيش جودات: زرار التنزيل مش معروض أصلًا.
    expect(find.textContaining('تنزيل · '), findsNothing);
    notifier.value = withRows();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.textContaining('تنزيل · 1080p'), findsOneWidget);
    expect(find.textContaining('تنزيل · صوت'), findsNothing);
  });

  testWidgets('زرار الموسيقى لسه بيفتح على الصوت', (tester) async {
    await open(
      tester,
      media: withRows(),
      loading: false,
      preferAudio: true,
    );
    expect(find.textContaining('تنزيل · صوت 128'), findsOneWidget);
    expect(find.textContaining('تنزيل · 1080p'), findsNothing);
  });
}

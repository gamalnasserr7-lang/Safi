import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo _media({required bool progressive}) => MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'https://youtu.be/demo',
      durationSeconds: 200,
      formats: [
        const FormatOption(
          id: 'v1',
          label: '1080p',
          sub: '1080p · 90 م.ب',
          kind: FormatKind.video,
          height: 1080,
          sizeBytes: 90000000,
          formatId: 'v1',
        ),
        if (progressive)
          const FormatOption(
            id: 'v2',
            label: '360p',
            sub: '360p · 20 م.ب',
            kind: FormatKind.video,
            height: 360,
            sizeBytes: 20000000,
            formatId: 'v2',
            hasAudio: true,
            playUrl: 'https://example.com/stream.mp4',
          ),
        const FormatOption(
          id: 'a1',
          label: 'صوت',
          sub: 'M4A · 3 م.ب',
          kind: FormatKind.audio,
          audioFormat: 'm4a',
          sizeBytes: 3000000,
        ),
      ],
    );

Future<void> _open(WidgetTester tester, MediaInfo media) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFormatSheet(
              context: context,
              media: media,
              folder: 'Movies/Safi',
              folders: SaveFolders.fallback,
              onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  // الشيت بيفتح على كروت النوع؛ بنختار فيديو عشان نوصل لسطح التنزيل.
  await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
  await tester.pumpAndSettle();
}

void main() {
  // صف «شاهد دلوقتي» اتشال من الشيت لما التشغيل المباشر بقى هو المسار
  // (DASH من نفس رد InnerTube): مفيش صف بيوعد بتجهيز، والاختبار بقى
  // بيتأكد إن الشيت بيعرض تنزيل بس — حتى لو الفيديو عنده ستريم مباشر.
  testWidgets('الشيت مافيهوش صف مشاهدة حتى لو فيه ستريم جواه صوت',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _media(progressive: true));
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(find.textContaining('بدون تنزيل'), findsNothing);
    expect(find.textContaining('تنزيل'), findsWidgets);
  });

  testWidgets('مافيش زرار ميت لما مفيش ستريم جاهز', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _media(progressive: false));
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(find.textContaining('تنزيل'), findsWidgets);
  });
}

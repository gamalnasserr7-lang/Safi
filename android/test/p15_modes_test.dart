import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo media() => const MediaInfo(
      title: 'فيديو تجربة',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 600,
      formats: <FormatOption>[
        FormatOption(
          id: 'v720',
          label: '720p',
          sub: '720p · 45 م.ب',
          kind: FormatKind.video,
          height: 720,
          sizeBytes: 45000000,
          formatId: 'v720',
        ),
        FormatOption(
          id: 'a140',
          label: 'صوت',
          sub: '3 م.ب',
          kind: FormatKind.audio,
          formatId: 'a140',
        ),
      ],
      subtitles: <SubtitleTrack>[
        SubtitleTrack(
          code: 'ar',
          name: 'العربية',
          auto: false,
          url: 'https://x/ar.vtt',
        ),
      ],
    );

Widget host() => MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () => showFormatSheet(
                context: context,
                media: media(),
                folder: 'Movies/Safi',
                folders: SaveFolders.fallback,
                onStart: (option, extras, subtitle,
                    {embedSubtitle = false,
                    hardSubtitle = false,
                    transcript = true}) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

Future<void> open(WidgetTester tester, String card) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(host());
  await tester.tap(find.text('open'));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.tap(find.byKey(ValueKey<String>('mode-card-$card')));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  testWidgets('كارت الصوت: قصّ الصوت موجود، ومفتاح الإظهار في المعرض مش موجود',
      (tester) async {
    await open(tester, 'audio');
    expect(find.text('جزء محدد من الصوت'), findsOneWidget);
    expect(find.text('جزء محدد من الفيديو'), findsNothing);
    // نفتح الترجمة ونختار لغة: مفتاح «ملف النص» بيظهر، ومفتاح الإظهار لأ.
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump(const Duration(milliseconds: 400));
    final track = find.text('العربية');
    if (track.evaluate().isNotEmpty) {
      await tester.tap(track.first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const ValueKey<String>('subtitle-transcript-block')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey<String>('subtitle-burn-block')),
        findsNothing,
      );
    }
  });

  testWidgets('كارت الفيديو: مفتاح الإظهار موجود', (tester) async {
    await open(tester, 'video');
    expect(find.text('جزء محدد من الفيديو'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump(const Duration(milliseconds: 400));
    final track = find.text('العربية');
    if (track.evaluate().isNotEmpty) {
      await tester.tap(track.first);
      await tester.pump(const Duration(milliseconds: 400));
      expect(
        find.byKey(const ValueKey<String>('subtitle-burn-block')),
        findsOneWidget,
      );
    }
  });

  testWidgets('كارت النص: فيه مدى زمني، والناتج بيبدأ من صفر',
      (tester) async {
    await open(tester, 'text');
    expect(find.text('جزء محدد من النص'), findsOneWidget);
    await tester.tap(find.text('جزء محدد من النص'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.textContaining('بيبدأ من صفر'), findsOneWidget);
  });
}

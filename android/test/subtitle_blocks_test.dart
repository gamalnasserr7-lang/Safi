import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo _media({int durationSeconds = 125}) => MediaInfo(
  title: 'فيديو تجربة',
  uploader: 'قناة',
  source: 'youtube',
  durationSeconds: durationSeconds,
  formats: const <FormatOption>[
    FormatOption(
      id: 'a',
      label: '720p',
      sub: 'MP4',
      kind: FormatKind.video,
      height: 720,
      formatId: '22',
    ),
  ],
  subtitles: const <SubtitleTrack>[
    SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://example.com/ar.vtt'),
    SubtitleTrack(
      code: 'en',
      name: 'English',
      auto: true,
      url: 'https://example.com/en.vtt',
    ),
    SubtitleTrack(code: 'fr', name: 'French', url: 'https://example.com/fr.vtt'),
  ],
);

/// بيفتح الشيت، بيختار ترجمة، وبيرجّع اللي اتبعت لـonStart.
Future<Map<String, Object?>> _start(
  WidgetTester tester, {
  bool burnOff = false,
  int durationSeconds = 125,
}) async {
  final captured = <String, Object?>{};
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () => showFormatSheet(
                  context: context,
                  media: _media(durationSeconds: durationSeconds),
                  folder: 'Movies/Safi',
                  folders: SaveFolders.fallback,
                  onStart:
                      (
                        option,
                        extras,
                        subtitle, {
                        embedSubtitle = false,
                        hardSubtitle = false,
                        transcript = true,
                      }) {
                        captured['subtitle'] = subtitle;
                        captured['hardSubtitle'] = hardSubtitle;
                        captured['transcript'] = transcript;
                      },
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
  await tester.tap(find.text('العربية'));
  await tester.pumpAndSettle();

  if (burnOff) {
    // الاختيار بقى بلوك واحد من اتنين: «في المعرض والتطبيقات» (ثابتة) أو
    // «في صافي وVLC فقط» (سريعة). التاني هو اللي مش بيدمج في الصورة.
    final side = find.byKey(const ValueKey<String>('subtitle-mode-side'));
    await tester.ensureVisible(side);
    await tester.pumpAndSettle();
    await tester.tap(side);
    await tester.pumpAndSettle();
  }

  await tester.ensureVisible(find.textContaining('تنزيل · '));
  await tester.pumpAndSettle();
  await tester.tap(find.textContaining('تنزيل · '));
  await tester.pumpAndSettle();
  return captured;
}

void main() {
  group('القايمة المصغّرة', () {
    test('عربي وإنجليزي بس، والباقي في الموسّعة', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية'),
        SubtitleTrack(code: 'en', name: 'English'),
        SubtitleTrack(code: 'fr', name: 'French'),
        SubtitleTrack(code: 'de', name: 'German'),
      ];
      expect(
        primarySubtitleTracks(tracks).map((t) => t.code),
        <String>['ar', 'en'],
      );
      expect(
        extraSubtitleTracks(tracks).map((t) => t.code),
        <String>['fr', 'de'],
      );
    });

    test('فيديو أصله فرنسي: القايمة مش فاضية', () {
      const tracks = <SubtitleTrack>[
        SubtitleTrack(code: 'fr', name: 'French'),
        SubtitleTrack(code: 'de', name: 'German'),
      ];
      expect(primarySubtitleTracks(tracks).length, 2);
      expect(extraSubtitleTracks(tracks), isEmpty);
    });
  });

  testWidgets('المفتاحين الافتراضيين مفتوحين: الفيديو والنص الاتنين', (tester) async {
    final start = await _start(tester);
    expect((start['subtitle'] as SubtitleTrack?)?.code, 'ar');
    expect(start['hardSubtitle'], isTrue);
    expect(start['transcript'], isTrue);
  });

  testWidgets('قفل مفتاح المعرض بيوقف دمج الترجمة في الصورة', (tester) async {
    final start = await _start(tester, burnOff: true);
    expect(start['hardSubtitle'], isFalse);
    // ملف النص لسه شغال: المفتاحين مستقلين.
    expect(start['transcript'], isTrue);
  });

  testWidgets('اختيار الترجمة بيسجّل ملف النص دايمًا: مفيش مفتاح بيقفله', (tester) async {
    // النص بقى بيتحفظ مع الترجمة دايمًا، ومفيش مفتاح منفصل ليه في الشيت.
    final start = await _start(tester);
    expect(start['transcript'], isTrue);
    expect(start['hardSubtitle'], isTrue);
    expect(
      find.byKey(const ValueKey<String>('subtitle-transcript-block')),
      findsNothing,
    );
  });

  testWidgets('تحذير الفيديو الطويل بيظهر بس والمفتاح مفتوح', (tester) async {
    await _start(tester, durationSeconds: 45 * 60);
    // الشيت بيتقفل بعد البدء، فبنعيد الفتح ونبص على النص.
    final captured = <String, Object?>{};
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _media(durationSeconds: 45 * 60),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart:
                        (
                          option,
                          extras,
                          subtitle, {
                          embedSubtitle = false,
                          hardSubtitle = false,
                          transcript = true,
                        }) => captured['ok'] = true,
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
    await tester.tap(find.text('العربية'));
    await tester.pumpAndSettle();

    expect(find.textContaining('فيديو ٤٥ دقيقة أو أكتر'), findsOneWidget);
    final side = find.byKey(const ValueKey<String>('subtitle-mode-side'));
    await tester.ensureVisible(side);
    await tester.pumpAndSettle();
    await tester.tap(side);
    await tester.pumpAndSettle();
    expect(find.textContaining('فيديو ٤٥ دقيقة أو أكتر'), findsNothing);
  });
}

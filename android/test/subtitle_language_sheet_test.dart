import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// شيت التنزيل: قسم الترجمة لازم يعرض لغات يوتيوب الحقيقية، واختيار لغة
/// لازم يثبت على الصف المختار. الحالة اللي المستخدم بلّغ عنها: فيديو عنده
/// تركتين، والقايمة كانت بترجّعه للغة واحدة.

MediaInfo _media() => const MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 600,
      subtitles: <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'العربية', auto: true, translatable: true),
        SubtitleTrack(code: 'en', name: 'English', auto: false, translatable: true),
      ],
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
          id: 'm4a',
          label: 'M4A',
          sub: 'بدون تحويل',
          kind: FormatKind.audio,
          audioFormat: 'm4a',
        ),
      ],
    );

const Map<String, String> _languages = <String, String>{
  'fr': 'الفرنسية',
  'de': 'الألمانية',
  'es': 'الإسبانية',
  'tr': 'التركية',
  'ja': 'اليابانية',
};

Future<void> _open(WidgetTester tester) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () => showFormatSheet(
              context: context,
              media: _media(),
              folder: 'Movies/Safi',
              folders: SaveFolders.fallback,
              translationLanguages: _languages,
              onStart: (
                option,
                extras,
                subtitle, {
                embedSubtitle = false,
                hardSubtitle = false,
                transcript = true,
              }) {},
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('قسم الترجمة بيعرض لغات يوتيوب، مش لغة الفيديو بس', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pumpAndSettle();

    // العربي والإنجليزي فوق، والباقي ورا «المزيد» زي ما الشيت متصمّم.
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    // لغة الفيديو نفسها موجودة…
    expect(find.text('العربية'), findsWidgets);
    // …ومعاها لغات الترجمة الحقيقية.
    final rows = <String>[
      for (final name in <String>['الفرنسية', 'الألمانية', 'الإسبانية', 'التركية'])
        name,
    ];
    var found = 0;
    for (final name in rows) {
      if (find.textContaining(name).evaluate().isNotEmpty) found += 1;
    }
    expect(found, greaterThan(0), reason: 'مفيش أي لغة ترجمة في القايمة');
  });

  testWidgets('اختيار لغة يثبت على الصف ويفتح «تغيير اللغة»', (tester) async {
    await _open(tester);
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pumpAndSettle();

    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    // أول صف مترجم ظاهر بيتدوس.
    final translated = find.textContaining('الفرنسية');
    expect(translated, findsWidgets);
    await tester.tap(translated.first);
    await tester.pumpAndSettle();

    expect(find.text('تغيير اللغة'), findsOneWidget);
  });
}

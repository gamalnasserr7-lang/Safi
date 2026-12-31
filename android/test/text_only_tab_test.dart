import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/text_only.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo media({bool withCaptions = true}) => MediaInfo(
      title: 'فيديو تجربة',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 120,
      formats: const <FormatOption>[
        FormatOption(
          id: 'v360',
          label: '360p',
          sub: '360p · 12 م.ب',
          kind: FormatKind.video,
          height: 360,
          sizeBytes: 12000000,
          formatId: 'v360',
        ),
        FormatOption(
          id: 'a140',
          label: 'صوت',
          sub: 'م.ب 3',
          kind: FormatKind.audio,
          formatId: 'a140',
        ),
      ],
      subtitles: withCaptions
          ? const <SubtitleTrack>[
              SubtitleTrack(code: 'en', name: 'English', auto: false, url: 'https://x/en.vtt'),
              SubtitleTrack(
                code: 'ar',
                name: 'العربية',
                auto: false,
                url: 'https://x/ar.vtt',
                translateTo: 'ar',
              ),
            ]
          : const <SubtitleTrack>[],
    );

Widget host({
  TextOnlySettings settings = const TextOnlySettings(),
  ValueChanged<TextOnlySettings>? onChanged,
  Future<void> Function(TextOnlySettings)? onStart,
  bool withCaptions = true,
}) =>
    MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showFormatSheet(
              context: context,
              media: media(withCaptions: withCaptions),
              folder: 'Movies/Safi',
              folders: SaveFolders.fallback,
              onStart: (option, extras, subtitle,
                  {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
              textSettings: settings,
              onTextSettings: onChanged,
              onStartTextOnly: onStart,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );

void main() {
  testWidgets('تلات كروت متراكبة بدل التابات', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    // المدخل بقى كروت: فيديو، صوت، نص فقط — واحد تحت التاني.
    expect(find.byKey(const ValueKey<String>('mode-card-video')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mode-card-audio')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('mode-card-text')), findsOneWidget);
    // الكروت متراكبة رأسيًا: كل واحد تحت اللي قبله.
    final videoY = tester.getTopLeft(find.byKey(const ValueKey<String>('mode-card-video'))).dy;
    final audioY = tester.getTopLeft(find.byKey(const ValueKey<String>('mode-card-audio'))).dy;
    final textY = tester.getTopLeft(find.byKey(const ValueKey<String>('mode-card-text'))).dy;
    expect(audioY, greaterThan(videoY));
    expect(textY, greaterThan(audioY));
  });

  testWidgets('تاب نص فقط: الأوضاع التلاتة ومفتاح التوقيت وصف المجلد', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نص فقط'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('text-output-original')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('text-output-arabic')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('text-output-both')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('text-timestamps')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('text-folder-row')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('text-folder-label')), findsOneWidget);
    expect(find.text('تحميل النص فقط'), findsOneWidget);
  });

  testWidgets('اختيار وضع بيغيّر الإعداد وبيتنفّذ بالزرار', (tester) async {
    TextOnlySettings? changed;
    TextOnlySettings? started;
    await tester.pumpWidget(host(
      onChanged: (next) => changed = next,
      onStart: (settings) async => started = settings,
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نص فقط'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('text-output-arabic')));
    await tester.pumpAndSettle();
    expect(changed?.output, TextOutput.arabic);
    await tester.tap(find.text('تحميل النص فقط'));
    await tester.pumpAndSettle();
    expect(started?.output, TextOutput.arabic);
  });

  testWidgets('فيديو بلا ترجمات: رسالة مفيش نص وزرار مقفول', (tester) async {
    await tester.pumpWidget(host(withCaptions: false));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-text')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('نص فقط'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('text-only-empty')), findsOneWidget);
    final button = tester.widget<FilledButton>(
      find.byKey(const ValueKey<String>('text-only-start')),
    );
    expect(button.onPressed, isNull);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

MediaInfo _fastMedia() => const MediaInfo(
  title: 'فيديو فيسبوك',
  uploader: 'صفحة',
  source: 'facebook',
  durationSeconds: 90,
  formats: <FormatOption>[
    FormatOption(
      id: 'fast-hd',
      label: 'HD',
      sub: 'أعلى جودة متاحة',
      kind: FormatKind.video,
      playUrl: 'https://example.com/hd.mp4',
    ),
    FormatOption(
      id: 'fast-sd',
      label: 'SD',
      sub: 'أقل حجم',
      kind: FormatKind.video,
      playUrl: 'https://example.com/sd.mp4',
    ),
  ],
  subtitles: <SubtitleTrack>[],
);

Future<void> _open(WidgetTester tester, {required bool withHook, required VoidCallback onTap}) async {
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
                  media: _fastMedia(),
                  folder: 'Movies/Safi',
                  folders: SaveFolders.fallback,
                  onMoreQualities: withHook ? () async => onTap() : null,
                  onStart:
                      (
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
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('مسار سريع: «جودات أخرى» موجود وبيفحص بالطلب', (tester) async {
    var asked = 0;
    await _open(tester, withHook: true, onTap: () => asked++);

    expect(find.text('جودات أخرى (من يوتيوب)'), findsOneWidget);
    await tester.ensureVisible(find.text('جودات أخرى (من يوتيوب)'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('جودات أخرى (من يوتيوب)'));
    await tester.pumpAndSettle();
    expect(asked, 1);
    // بعد ما اتشغّل مرة: الصف بيختفي، مفيش فحص تاني على نفس الفيديو.
    expect(find.text('جودات أخرى (من يوتيوب)'), findsNothing);
  });

  testWidgets('من غير المسار السريع: الصف مش موجود', (tester) async {
    await _open(tester, withHook: false, onTap: () {});
    expect(find.text('جودات أخرى (من يوتيوب)'), findsNothing);
  });
}

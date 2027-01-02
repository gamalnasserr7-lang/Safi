import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// فيديو بست جودات، زي اللي في لقطة المستخدم: القايمة أطول من الشاشة، فكان
/// بيدوس تنزيل والزرار بيقول 1080p والصفوف اللي قدامه 360p و240p و144p.
MediaInfo _sixQualities() => const MediaInfo(
      title: 'A1 English Listening Practice - Language Learning',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 223,
      formats: [
        FormatOption(
          id: 'v1080',
          label: '1080p',
          sub: '1080p · 90 م.ب',
          kind: FormatKind.video,
          height: 1080,
          sizeBytes: 90000000,
          formatId: 'v1080',
        ),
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
          id: 'v480',
          label: '480p',
          sub: '480p · 22 م.ب',
          kind: FormatKind.video,
          height: 480,
          sizeBytes: 22000000,
          formatId: 'v480',
        ),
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
          id: 'v240',
          label: '240p',
          sub: '240p · 7 م.ب',
          kind: FormatKind.video,
          height: 240,
          sizeBytes: 7000000,
          formatId: 'v240',
        ),
        FormatOption(
          id: 'v144',
          label: '144p',
          sub: '144p · 3 م.ب',
          kind: FormatKind.video,
          height: 144,
          sizeBytes: 3000000,
          formatId: 'v144',
        ),
        FormatOption(
          id: 'm4a',
          label: 'M4A',
          sub: 'بدون تحويل · 3.5 م.ب',
          kind: FormatKind.audio,
          sizeBytes: 3500000,
          audioFormat: 'm4a',
        ),
      ],
    );

Future<void> _open(WidgetTester tester, MediaInfo media, {bool watch = true}) async {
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
              onPrepareWatch: watch ? (option, onProgress) async => '/tmp/x.mp4' : null,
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
  // مفتاح الترجمة مقفول افتراضيًا، فمفيش أي حاجة عن الترجمة في الشيت.
  expect(find.text('عاوز الفيديو مترجم؟'), findsOneWidget);
  expect(find.byKey(const ValueKey<String>('subtitle-switch')), findsOneWidget);
}

/// صفوف InnerTube: مفيش formatId (مفيش تنزيل) وفيه رابط تشغيل.
MediaInfo _watchOnly() => const MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 223,
      formats: [
        FormatOption(
          id: 'fast-v-137',
          label: '2160p',
          sub: 'MP4',
          kind: FormatKind.video,
          height: 2160,
          sizeBytes: 2000000,
          playUrl: 'https://rr1---sn-x.googlevideo.com/videoplayback?itag=137',
        ),
        FormatOption(
          id: 'fast-a-140',
          label: 'صوت',
          sub: 'MP4',
          kind: FormatKind.audio,
          sizeBytes: 900000,
          hasAudio: true,
          playUrl: 'https://rr1---sn-x.googlevideo.com/videoplayback?itag=140',
        ),
      ],
    );

void main() {
  testWidgets('صف من رد InnerTube: زرار تنزيل حقيقي، ومفيش صف مشاهدة',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _watchOnly());

    // الشيت شيت تنزيل: الصف بيعرض تنزيل حقيقي (فيديو + صوت يندمجوا).
    expect(find.textContaining('تنزيل · 2160p'), findsOneWidget);
    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
    // ومفيش أي صف مشاهدة ولا كلام عن حدود التنزيل.
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(find.text('للمشاهدة بس'), findsNothing);
    expect(find.textContaining('مافيش تنزيل'), findsNothing);
  });

  testWidgets('صف من المحرك: الزرار لسه «تنزيل» وبيعرض الجودة والحجم',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    expect(find.textContaining('تنزيل · 1080p'), findsOneWidget);
    expect(find.byIcon(Icons.file_download_outlined), findsOneWidget);
  });


  testWidgets('الزرار والخيار اللي قدامه بيتفقوا: الأعلى جودة فوق والقايمة قصيرة',
      (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());

    // الزرار بيقول 1080p، وأول صف في القايمة 1080p برضه.
    expect(find.textContaining('تنزيل · 1080p'), findsOneWidget);
    expect(find.text('1080p'), findsOneWidget);
    // أربع جودات معروفة بالكتير، والواطية (144/240) مش موجودة خالص.
    expect(find.text('144p'), findsNothing);
    expect(find.text('240p'), findsNothing);
    // ومفيش «جودات أقل» خلاص: مفيش باقي يتخبى.
    expect(find.textContaining('جودات أقل'), findsNothing);
  });

  testWidgets('القايمة أربع صفوف بالكتير، وكلها ظاهرة من غير إخفاء',
      (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    // الأربعة المعروفة اللي عندنا: 1080 و720 و480 و360.
    for (final label in <String>['1080p', '720p', '480p', '360p']) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining('جودات أقل'), findsNothing);

    // نختار 480p (اسم فريد في الشيت): الزرار بيقول عليه، والاختيار ثابت.
    await tester.tap(find.text('480p'));
    await tester.pumpAndSettle();
    expect(find.textContaining('تنزيل · 480p'), findsOneWidget);
  });

  testWidgets('لو اختار جودة بنفسه، الزرار بيمشي على اختياره', (tester) async {
    tester.view.physicalSize = const Size(390, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    await tester.tap(find.text('720p'));
    await tester.pumpAndSettle();
    expect(find.textContaining('تنزيل · 720p'), findsOneWidget);
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
  });

  testWidgets('الشيت مفيهوش صف مشاهدة خالص', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await _open(tester, _sixQualities());
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(find.textContaining('بدون تنزيل'), findsNothing);
  });
}

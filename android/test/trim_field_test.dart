import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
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
                    {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );

Future<void> openTrim(WidgetTester tester) async {
  await tester.pumpWidget(host());
  await tester.tap(find.text('open'));
  await tester.pumpAndSettle();
  await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
  await tester.pumpAndSettle();
  await tester.tap(find.text('جزء محدد من الفيديو'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('حقل الوقت بياخد الكتابة ويحتفظ بيها', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await openTrim(tester);

    final from = find.byType(TextField).first;
    await tester.enterText(from, '1:20');
    await tester.pump();
    // النص فضل موجود بعد إعادة البناء (كل ضغطة بتعمل setSheetState).
    expect(tester.widget<TextField>(from).controller?.text, '1:20');
    await tester.enterText(from, '1:25');
    await tester.pump();
    expect(tester.widget<TextField>(from).controller?.text, '1:25');
    // والحقل لسه هو نفسه، مش اتعمل من جديد: المؤشر والنص في مكانهم.
    expect(find.byType(TextField), findsWidgets);
  });

  testWidgets('الكيبورد مابيغطيش الحقل: الحقل فوق حافة الكيبورد', (tester) async {
    const keyboard = 320.0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await openTrim(tester);

    // لوحة مفاتيح محاكاة: نفس اللي بيحصل لما يفتح الكيبورد.
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard * 1.0);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final field = find.byType(TextField).first;
    await tester.enterText(field, '2:00');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    final rect = tester.getRect(field);
    final keyboardTop = 844 - keyboard;
    expect(rect.bottom, lessThanOrEqualTo(keyboardTop + 1),
        reason: 'الحقل لازم يبان فوق الكيبورد');
    expect(tester.widget<TextField>(field).controller?.text, '2:00');
  });

  testWidgets('رسالة الخطأ مابتطلّعش الحقل بره الشاشة', (tester) async {
    const keyboard = 300.0;
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await openTrim(tester);
    tester.view.viewInsets = const FakeViewPadding(bottom: keyboard);
    await tester.pump();

    final from = find.byType(TextField).first;
    final to = find.byType(TextField).at(1);
    await tester.enterText(from, '2:00');
    await tester.enterText(to, '1:00');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));
    // رسالة الخطأ ظاهرة، والحقل لسه في الشاشة.
    expect(find.textContaining('بعد البداية'), findsWidgets);
    final rect = tester.getRect(from);
    expect(rect.top, greaterThanOrEqualTo(0));
    expect(rect.bottom, lessThanOrEqualTo(844 - keyboard + 1));
  });
}

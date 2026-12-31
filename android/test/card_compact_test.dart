import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

DownloadItem done({bool textOnly = false}) => DownloadItem(
      id: 'd1',
      title: 'عنوان منظف',
      label: '360p · Safi',
      phase: DownloadPhase.done,
      savedPath: '/storage/emulated/0/Movies/Safi/a.mp4',
      isTextOnly: textOnly,
      transcriptPath: textOnly ? 'content://x/y.txt' : null,
      expectedBytes: 4096,
    );

Widget host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  testWidgets('مفيش شريط «حذف من القائمة» عريض على الكارت', (tester) async {
    await tester.pumpWidget(host(DownloadRow(item: done(), onRemove: () {}, onOpen: () {})));
    expect(find.text('حذف من القائمة'), findsNothing);
  });

  testWidgets('⋮ فيه حذف بتأكيد، والتأكيد بينادي الحذف', (tester) async {
    var removed = 0;
    await tester.pumpWidget(host(DownloadRow(
      item: done(),
      onRemove: () => removed += 1,
      onOpen: () {},
    )));
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف من القائمة'));
    await tester.pumpAndSettle();
    expect(find.text('حذف من القائمة؟'), findsOneWidget);
    // إلغاء: مفيش حذف.
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(removed, 0);
    // تأكيد: حذف واحد.
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف من القائمة'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('row-remove-confirm')));
    await tester.pumpAndSettle();
    expect(removed, 1);
  });

  testWidgets('⋮ فيه الدرع والنص والترجمة لما يكونوا متاحين', (tester) async {
    final item = DownloadItem(
      id: 'd2',
      title: 'عنوان',
      label: '360p · Safi',
      phase: DownloadPhase.done,
      savedPath: '/storage/emulated/0/Movies/Safi/a.mp4',
      transcriptPath: 'content://x/a.txt',
    );
    await tester.pumpWidget(host(DownloadRow(
      item: item,
      onOpen: () {},
      onShield: () {},
      onOpenTranscript: () {},
    )));
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('الدرع'), findsOneWidget);
    expect(find.text('النص والترجمة'), findsOneWidget);
  });

  testWidgets('كارت نص: ⋮ من غير الدرع', (tester) async {
    await tester.pumpWidget(host(DownloadRow(
      item: done(textOnly: true),
      onOpen: () {},
      onShield: () {},
      onOpenTranscript: () {},
    )));
    await tester.tap(find.byKey(const ValueKey<String>('row-overflow')));
    await tester.pumpAndSettle();
    expect(find.text('الدرع'), findsNothing);
    expect(find.text('النص والترجمة'), findsOneWidget);
  });

  testWidgets('عند 360dp وبخط كبير: صف الأكشنز مايتعدّاش العرض', (tester) async {
    tester.view.physicalSize = const Size(360, 900);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

    await tester.pumpWidget(host(DownloadRow(
      item: done(),
      onOpen: () {},
      onShare: () {},
      onOpenFolder: () {},
      onShield: () {},
      onRemove: () {},
    )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

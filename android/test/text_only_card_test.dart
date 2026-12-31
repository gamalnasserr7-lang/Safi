import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_counts.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

DownloadItem textRow() => DownloadItem(
      id: 't1',
      title: 'فيديو تجربة',
      label: 'نص فقط · عربي + إنجليزي',
      phase: DownloadPhase.done,
      isTextOnly: true,
      expectedBytes: 4096,
      transcriptPath: 'content://x/y.txt',
    );

Widget host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: SingleChildScrollView(child: child)),
    );

void main() {
  testWidgets('كارت النص: بادج مميز وسطر اللغة والحجم', (tester) async {
    await tester.pumpWidget(host(DownloadRow(item: textRow())));
    expect(find.text('نص فقط'), findsOneWidget);
    expect(find.textContaining('عربي + إنجليزي'), findsWidgets);
    expect(find.textContaining('كيلوبايت'), findsOneWidget);
  });

  testWidgets('زرار الكارت الأساسي «افتح النص» وبيفتح المسار', (tester) async {
    var opened = 0;
    await tester.pumpWidget(host(DownloadRow(
      item: textRow(),
      onOpenTranscript: () => opened += 1,
    )));
    await tester.tap(find.text('افتح النص'));
    expect(opened, 1);
  });

  testWidgets('مفيش أزرار ميديا على كارت نص', (tester) async {
    await tester.pumpWidget(host(DownloadRow(
      item: textRow(),
      onOpen: () {},
      onShare: () {},
      onRemove: () {},
    )));
    // مفيش تشغيل/إيقاف/استكمال على كارت نص، والحذف في ⋮.
    expect(find.text('استكمال'), findsNothing);
    expect(find.text('إيقاف مؤقت'), findsNothing);
    expect(find.text('مشاركة'), findsOneWidget);
    expect(find.text('المجلد'), findsOneWidget);
    expect(find.text('حذف من القائمة'), findsNothing);
    expect(find.byKey(const ValueKey<String>('row-overflow')), findsOneWidget);
  });

  testWidgets('كارت نص خلص: مفيش شريط تقدّم', (tester) async {
    await tester.pumpWidget(host(DownloadRow(item: textRow())));
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });

  testWidgets('كارت شغّال: تقدّم وإيقاف وإلغاء بدل صف الخلاص', (tester) async {
    final active = DownloadItem(
      id: 'a1',
      title: 'فيديو',
      label: '360p · MP4',
      phase: DownloadPhase.running,
      percent: 42,
    );
    await tester.pumpWidget(host(DownloadRow(
      item: active,
      onPause: () {},
      onCancel: () {},
      onOpen: () {},
    )));
    expect(find.text('إيقاف مؤقت'), findsOneWidget);
    expect(find.text('إلغاء التنزيل'), findsOneWidget);
    expect(find.text('افتح النص'), findsNothing);
    expect(find.byType(LinearProgressIndicator), findsOneWidget);
  });

  test('العدّاد بيضم كارت النص في شريحته', () {
    final counts = downloadCounts(<DownloadItem>[
      textRow(),
      DownloadItem(id: 'v1', title: 'v', label: '360p', phase: DownloadPhase.done),
      DownloadItem(id: 'f1', title: 'f', label: '360p', phase: DownloadPhase.failed),
    ]);
    expect(counts.total, 3);
    expect(counts.done, 2);
    expect(counts.failed, 1);
    expect(counts.done + counts.failed + counts.live + counts.stopped, counts.total);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/widgets/download_row.dart';

/// «إعادة المحاولة» بتظهر بس لما يكون فيه رابط نعيد بيه فعلًا.
void main() {
  DownloadItem failedItem({String? url, String? playUrl}) => DownloadItem(
        id: 'job-1',
        title: 'فيديو',
        label: '720p',
        phase: DownloadPhase.failed,
        percent: 0,
        message: 'مش قادر أنزّل الجودة دي دلوقتي. جرّب تاني.',
        friendlyMessage: true,
        url: url,
        playUrl: playUrl,
      );

  Future<void> pump(WidgetTester tester, DownloadItem item,
      {VoidCallback? onRetry}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DownloadRow(item: item, onRetry: onRetry ?? () {}, onRemove: () {}),
      ),
    ));
    await tester.pump();
  }

  testWidgets('بلا رابط محفوظ: الزرار مش موجود', (tester) async {
    await pump(tester, failedItem());
    expect(find.text('إعادة المحاولة'), findsNothing);
  });

  testWidgets('رابط الصفحة محفوظ: الزرار موجود وبينادي الإعادة', (tester) async {
    var taps = 0;
    await pump(tester, failedItem(url: 'https://youtu.be/nq6kaMYdJhQ'),
        onRetry: () => taps++);
    expect(find.text('إعادة المحاولة'), findsOneWidget);
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    expect(taps, 1);
  });

  testWidgets('عنصر دمج رابط التشغيل محفوظ: الزرار موجود', (tester) async {
    await pump(tester, failedItem(playUrl: 'https://rr1---sn.googlevideo.com/x'));
    expect(find.text('إعادة المحاولة'), findsOneWidget);
  });

  testWidgets('الجملة الجاهزة بتظهر زي ما هي', (tester) async {
    await pump(tester, failedItem(url: 'https://youtu.be/nq6kaMYdJhQ'));
    expect(find.text('مش قادر أنزّل الجودة دي دلوقتي. جرّب تاني.'), findsOneWidget);
  });

  testWidgets('إجراء مالوش نداء بيبان باهت مش شغّال', (tester) async {
    final queued = DownloadItem(
      id: 'q',
      title: 'فيديو',
      label: '720p',
      phase: DownloadPhase.queued,
      percent: 0,
      url: 'https://youtu.be/nq6kaMYdJhQ',
    );
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: DownloadRow(item: queued, onMoveUp: null, onMoveDown: () {}),
      ),
    ));
    await tester.pump();

    double opacityOf(String label) => tester
        .widget<Opacity>(find.ancestor(of: find.text(label), matching: find.byType(Opacity)))
        .opacity;

    expect(opacityOf('قدّم'), lessThan(1));
    expect(opacityOf('أخّر'), 1);
  });
}

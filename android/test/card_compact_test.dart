import 'package:material_ui/material_ui.dart';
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
      onRemove: () {},
    )));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

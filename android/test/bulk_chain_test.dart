import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/bulk_download_screen.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/search_results.dart';

const List<PlaylistItem> _items = <PlaylistItem>[
  PlaylistItem(
    id: 'aaaaaaaaaaa',
    title: 'درس المونتاج من الصفر',
    url: 'https://www.youtube.com/watch?v=aaaaaaaaaaa',
    durationSeconds: 2521,
  ),
  PlaylistItem(
    id: 'bbbbbbbbbbb',
    title: 'قرآن كريم قبل النوم',
    url: 'https://www.youtube.com/watch?v=bbbbbbbbbbb',
    durationSeconds: 13337,
  ),
];

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: child),
    );

void main() {
  group('شريط الاختيار', () {
    testWidgets('الزرار بيقول العدد، و«تحميل الكل» بيظهر لما فيه لسه ناقص',
        (tester) async {
      var all = 0;
      await tester.pumpWidget(_host(SearchSelectionBar(
        count: 2,
        total: 5,
        onDownload: () {},
        onCancel: () {},
        onSelectAll: () => all++,
      )));
      expect(find.text('تنزيل (2)'), findsOneWidget);
      await tester.tap(find.text('تحميل الكل'));
      expect(all, 1);
    });

    testWidgets('الكل متحدد: «تحميل الكل» بيختفي والزرار بيفضل بالعدد',
        (tester) async {
      await tester.pumpWidget(_host(SearchSelectionBar(
        count: 5,
        total: 5,
        onDownload: () {},
        onCancel: () {},
        onSelectAll: () {},
      )));
      expect(find.text('تحميل الكل'), findsNothing);
      expect(find.text('تنزيل (5)'), findsOneWidget);
    });

    testWidgets('مفيش اختيار: الزرار مقفول ومش بيدّي عدد', (tester) async {
      await tester.pumpWidget(_host(SearchSelectionBar(
        count: 0,
        total: 5,
        onDownload: () {},
        onCancel: () {},
        onSelectAll: () {},
      )));
      expect(find.text('تنزيل'), findsOneWidget);
      final button = tester.widget<TextButton>(
        find.widgetWithText(TextButton, 'تنزيل'),
      );
      expect(button.onPressed, isNull);
    });
  });

  group('صفحة الدفعة', () {
    testWidgets('الدوسة على الصف بتفتح المشغّل من غير ما تشيل العنصر',
        (tester) async {
      final played = <String>[];
      await tester.pumpWidget(_host(BulkDownloadScreen(
        items: _items,
        onPlay: (item, batch) => played.add(item.url),
      )));
      await tester.tap(find.byKey(const ValueKey<String>('bulk-play-aaaaaaaaaaa')));
      await tester.pump();
      expect(played, <String>['https://www.youtube.com/watch?v=aaaaaaaaaaa']);
      // العنصر لسه في القايمة والعدد زي ما هو.
      expect(find.text('ابدأ تنزيل الكل (2)'), findsOneWidget);
    });

    testWidgets('«×» بيشيل العنصر من القايمة والعدد بينقص', (tester) async {
      await tester.pumpWidget(_host(BulkDownloadScreen(
        items: _items,
        onPlay: (_, _) {},
      )));
      await tester.tap(find.byKey(const ValueKey<String>('bulk-remove-aaaaaaaaaaa')));
      await tester.pump();
      expect(find.text('ابدأ تنزيل الكل (1)'), findsOneWidget);
    });

    testWidgets('من غير onPlay الصف مش بيدوس على حاجة', (tester) async {
      await tester.pumpWidget(_host(BulkDownloadScreen(items: _items)));
      final gesture = tester.widget<GestureDetector>(
        find.byKey(const ValueKey<String>('bulk-play-aaaaaaaaaaa')),
      );
      expect(gesture.onTap, isNull);
    });
  });
}

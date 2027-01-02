import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/search_results.dart';

const List<SearchResult> _results = <SearchResult>[
  SearchResult(
    id: 'a',
    title: 'قرآن كريم قبل النوم',
    url: 'https://youtu.be/a',
    thumbnailUrl: 'https://i.ytimg.com/vi/a/mqdefault.jpg',
    durationSeconds: 13337,
    uploader: 'قناة',
    viewCount: 481000,
  ),
  SearchResult(
    id: 'b',
    title: 'درس المونتاج من الصفر',
    url: 'https://youtu.be/b',
    thumbnailUrl: 'https://i.ytimg.com/vi/b/mqdefault.jpg',
    durationSeconds: 2521,
    uploader: 'قناة',
    viewCount: 12000,
  ),
];

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Scaffold(body: child),
    );

void main() {
  testWidgets('الدوسة الطويلة بتدخل وضع الاختيار', (tester) async {
    SearchResult? entered;
    await tester.pumpWidget(_host(SearchResultsList(
      results: _results,
      onPick: (_) {},
      onDownload: (_) {},
      onEnterSelection: (value) => entered = value,
      onToggleSelect: (_) {},
    )));
    await tester.pump();

    await tester.longPress(find.text('قرآن كريم قبل النوم'));
    expect(entered?.id, 'a');
  });

  testWidgets('في وضع الاختيار الدوس بيحدد مش بيشغّل', (tester) async {
    final toggled = <String>[];
    SearchResult? picked;
    await tester.pumpWidget(_host(SearchResultsList(
      results: _results,
      selecting: true,
      selectedIds: const <String>{'a'},
      onPick: (value) => picked = value,
      onDownload: (_) {},
      onToggleSelect: (value) => toggled.add(value.id),
      onEnterSelection: (_) {},
    )));
    await tester.pump();

    // علامة الاختيار بتبان على الصف المختار.
    expect(find.byIcon(Icons.check_circle_rounded), findsOneWidget);
    expect(find.byIcon(Icons.radio_button_unchecked_rounded), findsOneWidget);

    await tester.tap(find.text('درس المونتاج من الصفر'));
    expect(toggled, <String>['b']);
    expect(picked, isNull);
  });

  testWidgets('بدون وضع اختيار الدوس بيفضل تشغيل', (tester) async {
    SearchResult? picked;
    await tester.pumpWidget(_host(SearchResultsList(
      results: _results,
      onPick: (value) => picked = value,
      onDownload: (_) {},
      onEnterSelection: (_) {},
      onToggleSelect: (_) {},
    )));
    await tester.pump();
    expect(find.byIcon(Icons.check_circle_rounded), findsNothing);
    await tester.tap(find.text('درس المونتاج من الصفر'));
    expect(picked?.id, 'b');
  });

  testWidgets('شريط الاختيار بيعدّ المحدد وبيطلق تنزيل واحد', (tester) async {
    var downloads = 0;
    var cancels = 0;
    await tester.pumpWidget(_host(SearchSelectionBar(
      count: 3,
      onDownload: () => downloads++,
      onCancel: () => cancels++,
    )));
    await tester.pump();

    expect(find.text('3 محددين'), findsOneWidget);
    // الزرار بيقول العدد نفسه: «تنزيل (3)».
    await tester.tap(find.text('تنزيل (3)'));
    expect(downloads, 1);
    await tester.tap(find.text('إلغاء'));
    expect(cancels, 1);
  });

  testWidgets('شريط الاختيار بيمنع التنزيل وإحنا فاضيين', (tester) async {
    await tester.pumpWidget(_host(SearchSelectionBar(
      count: 0,
      onDownload: () {},
      onCancel: () {},
    )));
    await tester.pump();
    final button = tester.widget<TextButton>(
      find.widgetWithText(TextButton, 'تنزيل'),
    );
    expect(button.onPressed, isNull);
  });
}

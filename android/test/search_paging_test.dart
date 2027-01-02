import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/search_results.dart';

const _result = SearchResult(
  id: 'a',
  title: 'نتيجة',
  url: 'https://youtu.be/a',
  thumbnailUrl: 'https://i.ytimg.com/vi/a/mqdefault.jpg',
  uploader: 'قناة',
  viewCount: 1200,
);

Widget _list({
  required VoidCallback? onLoadMore,
  bool loadingMore = false,
  bool resultsDone = false,
}) =>
    MaterialApp(
      theme: buildTheme(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: SearchResultsList(
            results: const [_result],
            onPick: (_) {},
            onDownload: (_) {},
            onLoadMore: onLoadMore,
            loadingMore: loadingMore,
            resultsDone: resultsDone,
          ),
        ),
      ),
    );

void main() {
  testWidgets('آخر القايمة بيطلب الصفحة اللي بعدها لوحده', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_list(onLoadMore: () => calls++));
    await tester.pumpAndSettle();
    expect(calls, greaterThanOrEqualTo(1));
  });

  testWidgets('لما النتايج تخلص بيقول مفيش نتايج أكتر ومابيطلبش', (tester) async {
    var calls = 0;
    await tester.pumpWidget(_list(onLoadMore: () => calls++, resultsDone: true));
    await tester.pumpAndSettle();
    expect(calls, 0);
    expect(find.text('مفيش نتايج أكتر'), findsOneWidget);
  });

  testWidgets('وهو بيجيب بيوري دايرة مش كلام', (tester) async {
    await tester.pumpWidget(_list(onLoadMore: () {}, loadingMore: true));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('مفيش نتايج أكتر'), findsNothing);
  });
}

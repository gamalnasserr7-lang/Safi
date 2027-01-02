import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/search_results.dart';

const _result = SearchResult(
  id: 'a',
  title: 'قرآن كريم قبل النوم',
  url: 'https://youtu.be/a',
  thumbnailUrl: 'https://i.ytimg.com/vi/a/mqdefault.jpg',
  durationSeconds: 13337,
  uploader: 'قناة',
  viewCount: 481000,
);

void main() {
  testWidgets('الصورة مربوطة برابط النتيجة نفسه', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SearchResultsList(
            results: const [_result],
            onPick: (_) {},
            onDownload: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();

    final image = tester.widget<Image>(find.byType(Image).first);
    // الصورة بقت بتتفكّ بحجم معروض (ResizeImage حوالين NetworkImage)،
    // والمهم إن الرابط نفسه هو رابط النتيجة.
    final provider = image.image;
    final network = provider is ResizeImage
        ? provider.imageProvider as NetworkImage
        : provider as NetworkImage;
    expect(network.url, _result.thumbnailUrl);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
  });

  testWidgets('زرار التنزيل بيبعت النتيجة الصح', (tester) async {
    SearchResult? tapped;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SearchResultsList(
            results: const [_result],
            onPick: (_) {},
            onDownload: (value) => tapped = value,
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.tap(find.byIcon(Icons.download_rounded));
    expect(tapped?.id, 'a');
  });

  testWidgets('الدوسة على الصف نفسه بتروح لمسار التشغيل مش للتنزيل', (tester) async {
    SearchResult? picked;
    SearchResult? downloaded;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SearchResultsList(
            results: const [_result],
            onPick: (value) => picked = value,
            onDownload: (value) => downloaded = value,
          ),
        ),
      ),
    );
    await tester.pump();

    await tester.tap(find.text('قرآن كريم قبل النوم'));
    await tester.pump();
    expect(picked?.id, 'a');
    expect(downloaded, isNull);
  });

  testWidgets('الصف المشغول بيعرض دايرة بدل الزرار', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: SearchResultsList(
            results: const [_result],
            busyId: 'a',
            onPick: (_) {},
            onDownload: (_) {},
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.byIcon(Icons.download_rounded), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });

  test('عدد المشاهدات بالشكل العربي', () {
    // الأرقام عربية هندية: «٤٨١ ألف» مش «481 ألف».
    expect(formatViews(481000), '٤٨١ ألف مشاهدة');
    expect(formatViews(1500000), contains('مليون مشاهدة'));
    expect(formatViews(8300), '٨٫٣ ألف مشاهدة');
    expect(formatViews(null), isNull);
    expect(formatViews(0), isNull);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/search_results.dart';

/// الأماكن اللي سطح البحث ممكن يفشل فيها من غير ما حد ياخد باله: حقول ناقصة
/// في النتيجة، ورد قصير من المحرك، وضغطة على صف استخراجه بيفشل.
Future<void> _pumpList(
  WidgetTester tester,
  List<SearchResult> results, {
  String? busyId,
  void Function(SearchResult)? onDownload,
  void Function(SearchResult)? onPick,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: ListView(
            children: <Widget>[
              SearchResultsList(
                results: results,
                busyId: busyId,
                onPick: onPick ?? (_) {},
                onDownload: onDownload ?? (_) {},
                onLoadMore: () {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pump();
}

void main() {
  testWidgets('نتيجة من غير مدة ومن غير صورة: مفيش شارة مدة، ومكان الصورة هادي', (tester) async {
    await _pumpList(tester, const <SearchResult>[
      SearchResult(
        id: 'a',
        title: 'فيديو من غير بيانات',
        url: 'https://www.youtube.com/watch?v=a',
        thumbnailUrl: '',
      ),
    ]);

    // مفيش شارة مدة أصلًا لما المدة مش معروفة.
    expect(find.textContaining(':'), findsNothing);
    expect(find.byIcon(Icons.movie_outlined), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('عنوان طويل بيتقص على سطرين من غير ما يكسر الصف', (tester) async {
    await _pumpList(tester, const <SearchResult>[
      SearchResult(
        id: 'b',
        title: 'عنوان طويل جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا جدًا',
        url: 'https://www.youtube.com/watch?v=b',
        thumbnailUrl: '',
        durationSeconds: 3725,
        uploader: 'قناة طويلة الاسم برضه جدًا جدًا جدًا',
      ),
    ]);

    expect(find.text('1:02:05'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('الصف اللي بيتقرا: دوّارة مكان زرار التنزيل، ومفيش زرار بيكدب', (tester) async {
    await _pumpList(
      tester,
      const <SearchResult>[
        SearchResult(
          id: 'c',
          title: 'فيديو',
          url: 'https://www.youtube.com/watch?v=c',
          thumbnailUrl: '',
          durationSeconds: 60,
        ),
      ],
      busyId: 'c',
    );

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byIcon(Icons.download_rounded), findsNothing);
  });

  test('رد المحرك القصير: الحقل الناقص بيتعامل معاه كـ«مش معروف» مش صفر', () {
    final result = SearchResult.fromMap(<String, dynamic>{
      'id': 'd',
      'title': 'فيديو',
      'duration': null,
      'uploader': '',
      'thumbnail': '',
      'url': '',
    });
    expect(result.durationSeconds, isNull);
    expect(result.uploader, '');
    expect(result.thumbnailUrl, contains('/vi/d/'));
    expect(result.url, 'https://www.youtube.com/watch?v=d');
  });

  test('بحث فاشل بيرمي برسالة المحرك زي ما هي', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    const channel = MethodChannel('safi/ytdlp');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'search') {
        return <String, dynamic>{
          'ok': false,
          'results': <Map<String, dynamic>>[],
          'botChallenge': true,
          'error': 'يوتيوب طلب تأكيد إنك مش بوت. حدّث المحرك من الإعدادات، واستنى شوية، وجرّب تاني.',
        };
      }
      return null;
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));

    final service = YtdlpService();
    await expectLater(
      service.search('قهوة'),
      throwsA(isA<YtdlpUnavailable>().having(
        (error) => error.message,
        'message',
        contains('تأكيد إنك مش بوت'),
      )),
    );
  });
}

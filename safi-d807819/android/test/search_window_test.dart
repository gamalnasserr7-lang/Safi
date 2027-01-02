import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/search_window.dart';

/// صفحة أولى ٢٠، وبعدها ٤٠، وبعدها ٦٠، وبعد كده بتقف: السقف بيحمي الطلب من
/// إنه يكبر بلا نهاية، والقص في الكوتلن مكانش بيسمح بده قبل كده.
void main() {
  test('الصفحات: ٢٠ ثم ٤٠ ثم ٦٠ ثم سقف', () {
    expect(nextSearchLimit(0), 20);
    expect(nextSearchLimit(20), 40);
    expect(nextSearchLimit(40), 60);
    expect(nextSearchLimit(60), 60);
    expect(nextSearchLimit(59), 60);
  });

  test('صفحة قصيرة واحدة مش نهاية القايمة، والقصيرتين نهاية', () {
    // المحرك بيسقط عناصر مكسورة: ١٧ من ٢٠ مش معناه إن مفيش باقي.
    expect(searchExhausted(returned: 17, wanted: 20, shortStreak: 1), isFalse);
    expect(searchExhausted(returned: 17, wanted: 20, shortStreak: 2), isTrue);
    expect(searchExhausted(returned: 20, wanted: 20, shortStreak: 1), isFalse);
    // السقف نهاية مهما كان.
    expect(searchExhausted(returned: 60, wanted: 60, shortStreak: 1), isTrue);
    expect(searchExhausted(returned: 50, wanted: 60, shortStreak: 1), isTrue);
    // رد فاضي نهاية على طول.
    expect(searchExhausted(returned: 0, wanted: 20, shortStreak: 1), isTrue);
  });

  test('نتيجة حقيقية من المحرك بتتقري بكل حقولها', () {
    // نفس الشكل اللي الكوتلن بيبعته من رد ytsearch (مدقّق على فيديو حقيقي).
    final result = SearchResult.fromMap(<String, dynamic>{
      'id': 'nq6kaMYdJhQ',
      'title': 'طريقة عمل القهوة مثل الكافيهات',
      'duration': 225,
      'uploader': 'قناة طبخ من بغداد',
      'viewCount': 1250000,
      'thumbnail': 'https://i.ytimg.com/vi/nq6kaMYdJhQ/hq720.jpg',
      'url': 'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
    });
    expect(result.id, 'nq6kaMYdJhQ');
    expect(result.title, contains('القهوة'));
    expect(result.durationSeconds, 225);
    expect(result.uploader, 'قناة طبخ من بغداد');
    expect(result.thumbnailUrl, contains('nq6kaMYdJhQ'));
    expect(result.url, 'https://www.youtube.com/watch?v=nq6kaMYdJhQ');
  });

  test('نتيجة ناقصة الحقول بتكمّل الناقص بدل ما تفشل', () {
    final result = SearchResult.fromMap(<String, dynamic>{'id': 'abc'});
    // مفيش عنوان خالص: بنعرض كلمة عامة بدل نص فاضي.
    expect(result.title, 'فيديو');
    expect(result.url, 'https://www.youtube.com/watch?v=abc');
    expect(result.thumbnailUrl, contains('/vi/abc/'));
    expect(result.durationSeconds, isNull);
  });
}

// (حالات البحث الفاضية والفاشلة بتتغطى في widget test منفصل تحت)

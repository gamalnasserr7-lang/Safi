import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/format_utils.dart';

void main() {
  test('بيفكّ الكيانات الرقمية والمسماة', () {
    expect(decodeHtmlEntities('146K views &#x7; 3.4K reactions'), '146K views \u0007 3.4K reactions');
    expect(decodeHtmlEntities('a &amp; b'), 'a & b');
    expect(decodeHtmlEntities('&quot;اقتباس&quot;'), '"اقتباس"');
    expect(decodeHtmlEntities('&#39;x&#39;'), "'x'");
    expect(decodeHtmlEntities('&lt;b&gt;'), '<b>');
  });

  test('بيفكّ التشفير المزدوج اللي بييجي من الصفحات', () {
    expect(decodeHtmlEntities('146K views &amp;#x7; 3.4K'), '146K views \u0007 3.4K');
    expect(decodeHtmlEntities('a &amp;amp; b'), 'a & b');
  });

  test('النص العادي مابتغيرش', () {
    expect(decodeHtmlEntities('طريقة عمل القهوة'), 'طريقة عمل القهوة');
    expect(decodeHtmlEntities(''), '');
  });

  test('أسماء المصادر للمستخدم بالعربي', () {
    expect(sourceLabel('facebook_fast'), 'فيسبوك');
    expect(sourceLabel('tiktok_fast'), 'تيك توك');
    expect(sourceLabel('youtube'), 'يوتيوب');
    expect(sourceLabel('unknown_thing'), '');
  });
}

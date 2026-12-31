import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/fast_sources.dart';

void main() {
  test('المضيف والبروتوكول بحروف صغيرة، والمسار والاستعلام زي ما هم', () {
    // fb.watch قصير وحسّاس للحالة: تحويله لحروف صغيرة كان بيخلي كودين
    // مختلفين نفس المفتاح، فكود يتخدّم بدل التاني.
    expect(
      fastCacheKey('https://FB.watch/A1b2/'),
      'https://fb.watch/A1b2/',
    );
    expect(
      fastCacheKey('HTTPS://vm.TikTok.com/Zx9/?a=Bc'),
      'https://vm.tiktok.com/Zx9/?a=Bc',
    );
  });

  test('رابطان مختلفان في المسار مفاتيحهم مختلفة', () {
    expect(
      fastCacheKey('https://fb.watch/AAA') == fastCacheKey('https://fb.watch/aaa'),
      isFalse,
    );
  });

  test('رابط من غير مضيف بيرجع زي ما هو', () {
    expect(fastCacheKey('  not a url  '), 'not a url');
  });
}

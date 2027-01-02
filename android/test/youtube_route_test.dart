import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/browser_policy.dart';
import 'package:safi_app/services/browser_sites.dart';

/// يوتيوب مالوش صفحة جوّه صافي. الاختبارات دي بتحرس القاعدة نفسها: أي شكل
/// لرابط يوتيوب بيودّي على بحث صافي، ومفيش شكل بيفتح المتصفح الداخلي.
void main() {
  group('أشكال روابط يوتيوب', () {
    const forms = <String>[
      'https://www.youtube.com',
      'https://m.youtube.com/',
      'https://m.youtube.com/results?search_query=قرآن',
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      'https://youtube.com/shorts/abc',
      'https://youtu.be/dQw4w9WgXcQ',
      'youtube.com',
      'm.youtube.com',
      'youtu.be/abc',
      '  https://www.youtube.com/feed/subscriptions  ',
    ];

    for (final url in forms) {
      test('بيروح لبحث صافي: $url', () {
        expect(isYoutubeUrl(url), isTrue);
        expect(siteRouteFor(url), SiteRoute.safiSearch);
      });
    }
  });

  test('المواقع التانية بتفتح في المتصفح الداخلي', () {
    for (final url in <String>[
      'https://www.facebook.com/',
      'https://x.com/',
      'https://www.instagram.com/',
      'https://example.com/page',
      'example.com',
    ]) {
      expect(isYoutubeUrl(url), isFalse, reason: url);
      expect(siteRouteFor(url), SiteRoute.browser, reason: url);
    }
  });

  test('رابط فاضي أو مش مفهوم مش يوتيوب', () {
    expect(isYoutubeUrl(''), isFalse);
    expect(isYoutubeUrl('   '), isFalse);
    expect(isYoutubeUrl('بحث بالعربي'), isFalse);
    expect(isYoutubeUrl('https://notyoutube.com/watch?v=1'), isFalse);
    expect(isYoutubeUrl('https://youtube.com.evil.example/'), isFalse);
  });

  test('شريحة يوتيوب في صف المواقع بتودّي على البحث مش على صفحته', () {
    final youtube = browserSites.firstWhere((site) => site.name == 'YouTube');
    expect(isYoutubeUrl(youtube.url), isTrue);
    expect(siteRouteFor(youtube.url), SiteRoute.safiSearch);
  });

  test('باقي الشرائح بتفتح في المتصفح', () {
    for (final site in browserSites.where((site) => site.name != 'YouTube')) {
      expect(siteRouteFor(site.url), SiteRoute.browser, reason: site.name);
    }
  });
}

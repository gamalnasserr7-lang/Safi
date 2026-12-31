import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/browser_policy.dart';

void main() {
  group('قرار التنقّل', () {
    test('https و http بيكمّلوا', () {
      expect(BrowserPolicy.decide('https://www.youtube.com/watch?v=abc'), BrowserNavDecision.follow);
      expect(BrowserPolicy.decide('https://m.youtube.com/results?search_query=x'), BrowserNavDecision.follow);
      expect(BrowserPolicy.decide('https://youtu.be/abc'), BrowserNavDecision.follow);
      // نطاق محجوب مايتفتحش في المتصفح الداخلي، ولا بسب-دومين.
      expect(BrowserPolicy.decide('https://pornhub.com'), BrowserNavDecision.ignore);
      expect(BrowserPolicy.decide('https://www.pornhub.com/video/1'), BrowserNavDecision.ignore);
      expect(BrowserPolicy.decide('https://notporn.com'), BrowserNavDecision.follow);
      expect(BrowserPolicy.decide('http://example.com/x'), BrowserNavDecision.follow);
    });

    test('سطوح يوتيوب الممنوعة بتترفض: الرئيسية والريلز والإعدادات', () {
      for (final url in <String>[
        'https://m.youtube.com/',
        'https://www.youtube.com/',
        'https://m.youtube.com/feed/trending',
        'https://m.youtube.com/feed/subscriptions',
        'https://www.youtube.com/shorts/abc',
        'https://m.youtube.com/account',
        'https://m.youtube.com/settings',
        'https://m.youtube.com/premium',
      ]) {
        expect(BrowserPolicy.decide(url), BrowserNavDecision.ignore, reason: url);
      }
      // النتايج والفيديو والقناة مسموحين.
      for (final url in <String>[
        'https://m.youtube.com/results?search_query=x',
        'https://m.youtube.com/watch?v=abc',
        'https://www.youtube.com/@handle',
        'https://www.youtube.com/channel/UC123',
        'https://www.youtube.com/playlist?list=PL1',
      ]) {
        expect(BrowserPolicy.decide(url), BrowserNavDecision.follow, reason: url);
      }
    });

    test('أي مخطط تاني بيترفض في صمت', () {
      for (final url in <String>[
        'intent://watch#Intent;package=com.google.android.youtube;end',
        'market://details?id=com.google.android.youtube',
        'tel:+201000000000',
        'mailto:someone@example.com',
        'blob:https://m.youtube.com/1a2b3c',
        'data:text/html;base64,PHNjcmlwdD4=',
        'javascript:alert(1)',
        'about:blank',
      ]) {
        expect(BrowserPolicy.decide(url), BrowserNavDecision.ignore, reason: url);
      }
    });

    test('الرابط المكسور أو الفاضي بيترفض', () {
      expect(BrowserPolicy.decide(''), BrowserNavDecision.ignore);
      expect(BrowserPolicy.decide('   '), BrowserNavDecision.ignore);
    });

    test('روابط الميديا الخام بتتعرف كتنزيل', () {
      for (final url in <String>[
        'https://rr3---sn-abc.googlevideo.com/videoplayback?itag=22',
        'https://m.youtube.com/videoplayback?itag=18',
        'https://example.com/file.mp4',
        'https://example.com/audio.m4a',
        'https://example.com/clip.webm',
        'https://example.com/app.apk',
        'https://example.com/pack.zip',
      ]) {
        expect(BrowserPolicy.decide(url), BrowserNavDecision.ignore, reason: url);
        expect(BrowserPolicy.isDownloadAttempt(Uri.parse(url)), isTrue, reason: url);
      }
    });

    test('صفحة يوتيوب العادية مش تنزيل', () {
      final url = Uri.parse('https://m.youtube.com/results?search_query=%D9%85%D8%B1%D8%A7%D9%83%D8%A8');
      expect(BrowserPolicy.isDownloadAttempt(url), isFalse);
      expect(BrowserPolicy.decide(url.toString()), BrowserNavDecision.follow);
    });
  });

  group('فشل تحميل الصفحة', () {
    test('مورد فرعي فشل مش صفحة واقعة', () {
      expect(
        BrowserPolicy.isFatalLoadError(errorCode: -2, isForMainFrame: false),
        isFalse,
      );
    });

    test('الطلب الملغي مش خطأ', () {
      expect(BrowserPolicy.isFatalLoadError(errorCode: -999, isForMainFrame: true), isFalse);
    });

    test('الصفحة نفسها مفتحتش', () {
      expect(BrowserPolicy.isFatalLoadError(errorCode: -2, isForMainFrame: true), isTrue);
      expect(BrowserPolicy.isFatalLoadError(errorCode: -6, isForMainFrame: null), isTrue);
    });
  });

  test('عنوان البداية https ووكيل المستخدم مش WebView', () {
    expect(youtubeBrowserHome.startsWith('https://'), isTrue);
    expect(browserUserAgent.contains('Chrome/'), isTrue);
    expect(browserUserAgent.contains('wv'), isFalse);
  });
}

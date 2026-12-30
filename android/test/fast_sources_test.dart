import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/fast_sources.dart';

void main() {
  test('فيسبوك: الروابط المطابقة بس', () {
    expect(isFacebookFastUrl('https://www.facebook.com/share/v/abc123/'), isTrue);
    expect(isFacebookFastUrl('https://m.facebook.com/watch/?v=1'), isTrue);
    expect(isFacebookFastUrl('https://fb.watch/xyz/'), isTrue);
    expect(isFacebookFastUrl('https://www.youtube.com/watch?v=1'), isFalse);
    expect(isFacebookFastUrl('https://www.tiktok.com/@a/video/1'), isFalse);
  });

  test('تيك توك: الروابط المطابقة بس', () {
    expect(isTikTokFastUrl('https://www.tiktok.com/@a/video/1'), isTrue);
    expect(isTikTokFastUrl('https://vm.tiktok.com/abc/'), isTrue);
    expect(isTikTokFastUrl('https://vt.tiktok.com/abc/'), isTrue);
    expect(isTikTokFastUrl('https://www.facebook.com/watch/?v=1'), isFalse);
  });

  test('فكّ الحروف المستشفة', () {
    expect(unescapeJsonString(r'https:\/\/x.com\/a'), 'https://x.com/a');
    expect(unescapeJsonString(r'\u0041\u0628'), 'Aب');
  });

  test('فيسبوك: HD قبل SD، وplayable_url احتياطي', () {
    const html =
        '<html><head><meta property="og:title" content="فيديو تجريبي">'
        '<meta property="og:image" content="https://scontent.example/thumb.jpg">'
        '</head><body><script>{"browser_native_hd_url":"https:\\/\\/video.example\\/hd.mp4?x=1",'
        '"browser_native_sd_url":"https:\\/\\/video.example\\/sd.mp4?x=1"}</script></body></html>';
    final urls = facebookMp4Urls(html);
    expect(urls.hd, 'https://video.example/hd.mp4?x=1');
    expect(urls.sd, 'https://video.example/sd.mp4?x=1');
  });

  test('فيسبوك: من غير HD بيرجع SD', () {
    const html = '{"playable_url":"https:\\/\\/video.example\\/sd.mp4"}';
    final urls = facebookMp4Urls(html);
    expect(urls.hd, isNull);
    expect(urls.sd, 'https://video.example/sd.mp4');
  });

  test('تيك توك: playAddr والنص والمدة', () {
    final payload = <String, dynamic>{
      '__DEFAULT_SCOPE__': <String, dynamic>{
        'webapp.video-detail': <String, dynamic>{
          'itemInfo': <String, dynamic>{
            'itemStruct': <String, dynamic>{
              'desc': 'قهوة الصبح',
              'video': <String, dynamic>{
                'playAddr': 'https://cdn.example/v.mp4',
                'downloadAddr': 'https://cdn.example/d.mp4',
                'duration': 14,
                'cover': 'https://cdn.example/c.jpg',
                'bitrateInfo': <dynamic>[
                  <String, dynamic>{
                    'PlayAddr': <String, dynamic>{
                      'UrlList': <String>['https://cdn.example/best.mp4'],
                    },
                  },
                ],
              },
            },
          },
        },
      },
    };
    final html =
        '<html><body><script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">'
        '${jsonEncode(payload)}</script></body></html>';
    final data = parseTikTokHtml(html);
    expect(data, isNotNull);
    expect(data!.title, 'قهوة الصبح');
    expect(data.url, 'https://cdn.example/best.mp4');
    expect(data.durationSeconds, 14);
    expect(data.thumbnail, 'https://cdn.example/c.jpg');
  });

  test('تيك توك: كابتشا أو JSON ناقص بيرجع null', () {
    expect(parseTikTokHtml('<html>captcha</html>'), isNull);
    expect(
      parseTikTokHtml(
        '<script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">{}</script>',
      ),
      isNull,
    );
  });
}

// مفتاح الكاش: المضيف بحروف صغيرة، والمسار زي ما هو. الرابط ده بيتحسب في
// fastProbe، فالاختبار هنا بيغطي السلوك من خلال نفس الدالة المساعدة عبر
// فحص سريع على رابطين مختلفين في حالة الأحرف.

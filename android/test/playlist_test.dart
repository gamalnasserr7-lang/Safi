import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/url_validator.dart';

void main() {
  group('كشف روابط القوائم والقنوات', () {
    test('روابط playlist بتتعرف', () {
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/playlist?list=PL123'), isTrue);
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/watch?v=abc&list=PL123'), isTrue);
      expect(UrlValidator.looksLikePlaylist('https://youtu.be/abc?list=PL123'), isTrue);
    });

    test('روابط القنوات بتتعرف', () {
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/@safi'), isTrue);
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/channel/UC123'), isTrue);
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/c/SafiChannel'), isTrue);
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/user/safi'), isTrue);
    });

    test('الفيديو العادي مش قائمة', () {
      expect(UrlValidator.looksLikePlaylist('https://www.youtube.com/watch?v=abc'), isFalse);
      expect(UrlValidator.looksLikePlaylist('https://youtu.be/abc'), isFalse);
      expect(UrlValidator.looksLikePlaylist('https://example.com/video.mp4'), isFalse);
      expect(UrlValidator.looksLikePlaylist(''), isFalse);
      expect(UrlValidator.looksLikePlaylist('مش رابط'), isFalse);
    });
  });

  group('قراءة عناصر القائمة', () {
    test('حقول ناقصة بتاخد قيم افتراضية', () {
      final item = PlaylistItem.fromMap(<String, dynamic>{'id': 'abc'});
      expect(item.title, 'بدون عنوان');
      expect(item.url, 'https://www.youtube.com/watch?v=abc');
      expect(item.durationSeconds, isNull);
      expect(item.thumbnailUrl, '');
    });

    test('العنوان والرابط والمدة بيتقروا', () {
      final item = PlaylistItem.fromMap(<String, dynamic>{
        'id': 'abc',
        'title': 'الحلقة الأولى',
        'url': 'https://www.youtube.com/watch?v=abc',
        'duration': 754,
        'thumbnail': 'https://i.ytimg.com/vi/abc/mqdefault.jpg',
      });
      expect(item.title, 'الحلقة الأولى');
      expect(item.durationSeconds, 754);
      expect(item.thumbnailUrl, isNotEmpty);
    });

    test('إجمالي المدة بيجمع اللي معروف', () {
      const playlist = PlaylistInfo(title: 'قائمة', items: [
        PlaylistItem(id: 'a', title: 'أ', url: 'u1', durationSeconds: 60),
        PlaylistItem(id: 'b', title: 'ب', url: 'u2', durationSeconds: 120),
        PlaylistItem(id: 'c', title: 'ج', url: 'u3'),
      ]);
      expect(playlist.totalSeconds, 180);
    });
  });
}

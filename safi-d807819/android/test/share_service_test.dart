import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/share_service.dart';

void main() {
  group('أول رابط في نص مشترك', () {
    test('يوتيوب: العنوان وبعده الرابط', () {
      expect(
        firstUrlIn('شرح رياضيات — التفاضل\nhttps://youtu.be/dQw4w9WgXcQ?si=abc123'),
        'https://youtu.be/dQw4w9WgXcQ?si=abc123',
      );
    });

    test('تيك توك: نص فيه اسم المستخدم والرابط', () {
      expect(
        firstUrlIn('شوف الفيديو ده على TikTok https://www.tiktok.com/@x/video/7312345678901234567?is_from_webapp=1'),
        'https://www.tiktok.com/@x/video/7312345678901234567?is_from_webapp=1',
      );
    });

    test('الرابط الأول بس لو فيه أكتر من واحد', () {
      expect(
        firstUrlIn('https://a.example/x ثم https://b.example/y'),
        'https://a.example/x',
      );
    });

    test('بيشيل علامات الترقيم في الآخر', () {
      expect(firstUrlIn('شوف: https://example.com/v.mp4).'), 'https://example.com/v.mp4');
      expect(firstUrlIn('(https://example.com/v)'), 'https://example.com/v');
    });

    test('نص من غير رابط بيرجع null', () {
      expect(firstUrlIn('كلام عادي من غير روابط'), isNull);
      expect(firstUrlIn(''), isNull);
      expect(firstUrlIn(null), isNull);
      expect(firstUrlIn('ftp://example.com/x'), isNull);
    });
  });
}

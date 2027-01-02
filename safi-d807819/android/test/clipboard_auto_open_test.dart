import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/url_validator.dart';

/// الفتح التلقائي: رابط حقيقي بس هو اللي بيفتح شاشة التنزيل بعد شاشة الصلاة.
/// أي نص عادي في الحافظة بيسيب الشاشة العادية.
void main() {
  test('رابط يوتيوب بيتفتح تلقائيًا', () {
    expect(
      UrlValidator.autoOpenTarget(
        enabled: true,
        text: 'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
      ),
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
  });

  test('نص عادي مابيفتحش حاجة', () {
    for (final text in <String>[
      'السلام عليكم',
      '1234567890',
      'شوف الفيديو ده بعدين',
      '',
      '   ',
    ]) {
      expect(
        UrlValidator.autoOpenTarget(enabled: true, text: text),
        isNull,
        reason: 'اتفتح على: $text',
      );
    }
  });

  test('الميزة مقفولة: مفيش فتح تلقائي', () {
    expect(
      UrlValidator.autoOpenTarget(
        enabled: false,
        text: 'https://youtu.be/dQw4w9WgXcQ',
      ),
      isNull,
    );
  });
}

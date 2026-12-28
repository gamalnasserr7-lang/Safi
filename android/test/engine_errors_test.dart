import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/engine_errors.dart';

void main() {
  test('اسم الكلاس بيتشال من أول الرسالة', () {
    expect(stripErrorPrefix('IllegalStateException: ماعرفتش'), 'ماعرفتش');
    expect(stripErrorPrefix('PlatformException: خطأ'), 'خطأ');
    expect(stripErrorPrefix('مفيش نت'), 'مفيش نت');
  });

  test('مفيش نت بيتقال صريح', () {
    expect(humanEngineError('SocketException: Failed host lookup: youtube.com'), noInternetMessage);
    expect(humanEngineError('Connection timed out'), noInternetMessage);
    expect(humanEngineError('getaddrinfo ENOTFOUND'), noInternetMessage);
  });

  test('رابط مش مدعوم وفيديو مقيّد ليهم جملهم', () {
    expect(humanEngineError('Unsupported URL: https://x'), unsupportedLinkMessage);
    expect(humanEngineError('Private video, sign in'), restrictedVideoMessage);
    expect(humanEngineError('Video unavailable'), restrictedVideoMessage);
  });

  test('بطء الاستخراج مابيوصلش للمستخدم كنص تقني', () {
    final message = humanEngineError('IllegalStateException: الاستخراج أخد وقت أطول من المسموح');
    expect(message, tooSlowMessage);
    expect(message.contains('Exception'), isFalse);
  });

  test('أي خطأ تاني بيبقى جملة عامة من غير تفاصيل', () {
    final message = humanEngineError('IndexError: list index out of range');
    expect(message, genericEngineMessage);
    expect(message.contains('IndexError'), isFalse);
    expect(humanEngineError(null), genericEngineMessage);
    expect(humanEngineError('   '), genericEngineMessage);
  });
}

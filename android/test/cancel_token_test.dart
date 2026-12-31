import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/cancel_token.dart';

void main() {
  test('التوكن بيبدأ شغّال وبيقفل مرة واحدة', () {
    final token = CancelToken();
    expect(token.isCancelled, isFalse);
    expect(token.cancelled, isFalse);
    token.throwIfCancelled(); // مش بيرمي
    token.cancel();
    expect(token.isCancelled, isTrue);
    expect(token.cancelled, isTrue);
  });

  test('throwIfCancelled بيرمي CancelledException بعد الإلغاء', () {
    final token = CancelToken()..cancel();
    expect(() => token.throwIfCancelled(), throwsA(isA<CancelledException>()));
  });

  test('الإلغاء نهائي: مفيش إعادة تشغيل', () {
    final token = CancelToken()..cancel()..cancel();
    expect(token.isCancelled, isTrue);
  });

  test('توكنين مستقلين', () {
    final a = CancelToken();
    final b = CancelToken()..cancel();
    expect(a.isCancelled, isFalse);
    expect(b.isCancelled, isTrue);
  });
}

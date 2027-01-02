import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/engine_errors.dart';

/// كل نوع فشل بيطلع جملة مختلفة: مفيش «الاتصال بطيء» لكل حاجة.
void main() {
  test('يوتيوب رفض الطلب: جملة الرفض', () {
    expect(humanEngineError('Sign in to confirm', kind: 'REJECTED'), rejectedMessage);
    expect(rejectedMessage, 'يوتيوب رفض الطلب.');
  });

  test('مفيش جودات رغم نجاح الاستخراج: جملة مستقلة', () {
    expect(humanEngineError('x', kind: 'NO_FORMATS'), noFormatsMessage);
    expect(noFormatsMessage, 'الفيديو ده مافيهوش جودة تشتغل أو تتنزّل.');
  });

  test('باقي الأنواع بتوصل لجملها الصح', () {
    expect(humanEngineError('x', kind: 'NO_NETWORK'), noInternetMessage);
    expect(humanEngineError('x', kind: 'TIMEOUT'), tooSlowMessage);
    expect(humanEngineError('x', kind: 'UNAVAILABLE'), restrictedVideoMessage);
    expect(humanEngineError('x', kind: 'ENGINE'), genericEngineMessage);
  });

  test('من غير نوع، النص لسه بيتحلل زي الأول', () {
    expect(humanEngineError('Read timed out'), tooSlowMessage);
    expect(humanEngineError('Unable to resolve host'), noInternetMessage);
    expect(humanEngineError('Private video'), restrictedVideoMessage);
    expect(humanEngineError(''), genericEngineMessage);
  });

  test('أنواع الرفض الجديدة كلها بجملة الرفض، مش «فيديو خاص»', () {
    for (final kind in <String>['HTTP_403', 'HTTP_429', 'THROTTLED', 'LOGIN_REQUIRED', 'PO_TOKEN', 'JS_CHALLENGE']) {
      expect(humanEngineError('x', kind: kind), rejectedMessage, reason: kind);
    }
  });

  test('خطأ سيرفر يوتيوب (5xx) مش «شبكة» ومش «بطء»', () {
    expect(humanEngineError('x', kind: 'HTTP_5XX'), genericEngineMessage);
  });

  test('فشل DNS بيقول «مفيش نت» مش «بطء»', () {
    expect(humanEngineError('x', kind: 'DNS'), noInternetMessage);
  });

  test('الرفض مابيتحولش لجملة «فيديو خاص»', () {
    expect(humanEngineError('Sign in to confirm', kind: 'REJECTED'), isNot(restrictedVideoMessage));
  });
}

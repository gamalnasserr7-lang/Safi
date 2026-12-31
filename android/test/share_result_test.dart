import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/share_result.dart';

void main() {
  test('الرد القديم (بوليان) بيتقرا صح', () {
    expect(ShareOutcome.fromRaw(true).ok, isTrue);
    expect(ShareOutcome.fromRaw(false).ok, isFalse);
    expect(ShareOutcome.fromRaw(null).ok, isFalse);
  });

  test('الخريطة الجديدة: نجاح وكود فشل', () {
    final ok = ShareOutcome.fromRaw(<String, dynamic>{
      'ok': '1',
      'err': '',
      'detail': 'content://media/external/video/media/42',
    });
    expect(ok.ok, isTrue);
    expect(ok.err, isEmpty);

    final failed = ShareOutcome.fromRaw(<String, dynamic>{
      'ok': '0',
      'err': 'no_app',
      'detail': 'ActivityNotFoundException',
    });
    expect(failed.ok, isFalse);
    expect(failed.err, 'no_app');
    expect(failed.detail, 'ActivityNotFoundException');
  });

  test('كل كود فشل ليه جملة مختلفة، وكلها عربي من غير حروف لاتينية', () {
    final messages = <String>{
      for (final code in <String>['no_path', 'no_uri', 'no_app', 'grant_failed', 'error', ''])
        shareFailureMessage(ShareOutcome(ok: false, err: code)),
    };
    // خمس جمل مختلفة: «مفيش تطبيق» مش زي «الملف اتمسح» مش زي «خطأ».
    // الكود الفاضي بيروح على جملة «حصل خطأ» زي كود error بالظبط.
    expect(messages.length, 5);
    expect(
      shareFailureMessage(const ShareOutcome(ok: false)),
      shareFailureMessage(const ShareOutcome(ok: false, err: 'error')),
    );
    for (final text in messages) {
      expect(text.trim(), isNotEmpty);
      expect(RegExp(r'[A-Za-z]').hasMatch(text), isFalse, reason: text);
    }
  });

  test('الملف المتمسوح بيقول إنه مش موجود مش «مفيش تطبيق»', () {
    expect(
      shareFailureMessage(const ShareOutcome(ok: false, err: 'no_uri')),
      contains('مش لاقي الملف'),
    );
    expect(
      shareFailureMessage(const ShareOutcome(ok: false, err: 'no_app')),
      contains('مفيش تطبيق'),
    );
  });
}

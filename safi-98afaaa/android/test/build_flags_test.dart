import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/build_flags.dart';

/// الاختبار اللي في admin_hidden_test بيقفل العلم بنفسه في setUp وبعدها بيتأكد
/// إنه مقفول، يعني بيمتحن نفسه. الاختبار ده بيقرا القيمة المكتوبة في الملف،
/// فلو حد فتح أدوات المطوّر في النسخة اللي بتتوزّع، الـCI يبقى أحمر.
void main() {
  test('أدوات المطوّر مقفولة في الملف اللي بيتوزّع', () {
    final source = File('lib/build_flags.dart').readAsStringSync();
    expect(
      source.contains('developerTools = false'),
      isTrue,
      reason: 'أدوات المطوّر لازم تفضل مقفولة في نسخة المستخدم.',
    );
  });

  test('القيمة وقت التشغيل مقفولة', () {
    expect(SafiBuild.developerTools, isFalse);
  });
}

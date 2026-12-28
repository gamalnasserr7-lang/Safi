import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/redact.dart';

/// التقرير بيتطلع من التطبيق: ممنوع فيه توقيع أو توكن أو بيانات دخول.
void main() {
  test('الاستعلام الموقّع بيتشال وفيه v وitag بيفضلوا', () {
    final out = redactUrl(
      'https://rr3---sn-abc.googlevideo.com/videoplayback?expire=1767000000&sig=SECRETSIG&v=abc123DEF45&itag=22&token=T',
    );
    expect(out, 'https://rr3---sn-abc.googlevideo.com/videoplayback?v=abc123DEF45&itag=22');
    expect(out, isNot(contains('SECRETSIG')));
    expect(out, isNot(contains('expire')));
    expect(out, isNot(contains('token')));
  });

  test('يوتيوب: قائمة التشغيل والتتبّع بيتشالوا', () {
    expect(
      redactUrl('https://www.youtube.com/watch?v=dQw4w9WgXcQ&list=PL1&index=4&si=TRACK'),
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ',
    );
  });

  test('بيانات الدخول جوه الرابط بتتشال', () {
    expect(redactUrl('https://user:pass@example.com/f.mp4?sig=x'), 'https://example.com/f.mp4');
  });

  test('نص عادي مابيتغيّرش', () {
    expect(redactText('probe: starting'), 'probe: starting');
  });

  test('سطر فيه رابط وهيدر سرّي بيتنضف كله', () {
    final out = redactText(
      'args: --add-header "Cookie: SECRET" -f 22 https://x.example/v?sig=S&v=abc123DEF45',
    );
    expect(out, contains('Cookie: <redacted>'));
    expect(out, isNot(contains('SECRET')));
    expect(out, isNot(contains('sig=S')));
    expect(out, contains('v=abc123DEF45'));
  });

  test('أكتر من رابط في نفس السطر', () {
    final out = redactText(
      'a https://x.example/a?sig=1 b https://y.example/b?token=2&v=abc123DEF45',
    );
    expect(out, isNot(contains('sig=1')));
    expect(out, isNot(contains('token=2')));
    expect(out, contains('https://x.example/a'));
    expect(out, contains('https://y.example/b?v=abc123DEF45'));
  });
}

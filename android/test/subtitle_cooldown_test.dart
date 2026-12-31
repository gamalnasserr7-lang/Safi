import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitle_cooldown.dart';

void main() {
  final now = DateTime(2026, 12, 31, 0, 30);

  test('المفتاح: هوست + اللغة الأساسية', () {
    expect(
      SubtitleCooldown.keyFor(
        url: 'https://www.youtube.com/api/timedtext?lang=ar',
        trackCode: 'ar_AR',
      ),
      'www.youtube.com|ar',
    );
    expect(
      SubtitleCooldown.keyFor(
        url: 'https://www.youtube.com/api/timedtext?lang=ar',
        trackCode: 'ar-en-GB',
      ),
      'www.youtube.com|ar',
    );
    expect(
      SubtitleCooldown.keyFor(url: 'https://other.example/x', trackCode: 'en'),
      'other.example|en',
    );
  });

  test('429 بيفتح كولداون، والنجاح بيمسحه', () {
    final cooldown = SubtitleCooldown();
    const key = 'youtube.com|ar';
    expect(cooldown.isCoolingDown(key, now), isFalse);
    final wait = cooldown.register429(key, now);
    expect(wait, subtitleCooldownBase.inSeconds);
    expect(cooldown.isCoolingDown(key, now), isTrue);
    expect(cooldown.secondsLeft(key, now), wait);
    // بعد ما الوقت يعدّي، مسموح تاني.
    expect(cooldown.isCoolingDown(key, now.add(wait == 0 ? Duration.zero : const Duration(minutes: 3, seconds: 1))), isFalse);
    cooldown.registerSuccess(key);
    expect(cooldown.isCoolingDown(key, now), isFalse);
  });

  test('التكرار بيطوّل الكولداون لحد سقف', () {
    final cooldown = SubtitleCooldown();
    const key = 'youtube.com|ar';
    var t = now;
    final waits = <int>[];
    for (var i = 0; i < 6; i++) {
      waits.add(cooldown.register429(key, t));
      t = t.add(Duration(seconds: waits.last + 1));
    }
    expect(waits.first, subtitleCooldownBase.inSeconds);
    expect(waits[1], greaterThan(waits[0]));
    expect(waits.last, lessThanOrEqualTo(subtitleCooldownMax.inSeconds));
  });

  test('هوست تاني مش مقفول', () {
    final cooldown = SubtitleCooldown()..register429('a.example|ar', now);
    expect(cooldown.isCoolingDown('a.example|ar', now), isTrue);
    expect(cooldown.isCoolingDown('b.example|ar', now), isFalse);
  });

  test('الرسالة مختلفة عن «مفيش ترجمة»', () {
    expect(subtitleRateLimitedMessage.contains('جرّب بعد شوية'), isTrue);
    expect(subtitleRateLimitedMessage.contains('مفيش'), isFalse);
  });
}

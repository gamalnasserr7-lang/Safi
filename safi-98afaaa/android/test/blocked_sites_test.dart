import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/url_validator.dart';

void main() {
  group('المواقع المرفوضة', () {
    test('النطاق نفسه مرفوض', () {
      for (final domain in <String>['pornhub.com', 'xvideos.com', 'onlyfans.com']) {
        expect(
          UrlValidator.problem('https://$domain/watch?v=1'),
          UrlValidator.blockedMessage,
          reason: domain,
        );
      }
    });

    test('النطاق الفرعي مرفوض مع الأصل', () {
      for (final host in <String>['m.pornhub.com', 'www.xnxx.com', 'de.xhamster.com']) {
        expect(
          UrlValidator.problem('https://$host/v/1'),
          UrlValidator.blockedMessage,
          reason: host,
        );
      }
    });

    test('المواقع العادية مسموحة', () {
      for (final url in <String>[
        'https://www.youtube.com/watch?v=abc',
        'https://youtu.be/abc',
        'https://vimeo.com/123',
        'https://example.com/video',
      ]) {
        expect(UrlValidator.problem(url), isNull, reason: url);
      }
    });

    test('الرفض بيحصل من غير أي شبكة، والرسالة بتقول السبب', () {
      final reason = UrlValidator.problem('https://pornhub.com/view_video.php?viewkey=1');
      expect(reason, isNotNull);
      expect(reason, contains('مش مسموح في صافي'));
      expect(reason, isNot(contains('المحرك')));
    });

    test('نطاق شبه الاسم مش بيتمسك بالغلط', () {
      expect(UrlValidator.problem('https://notpornhub.com/v/1'), isNull);
      expect(UrlValidator.problem('https://pornhub.com.evil.example/v/1'), isNull);
    });
  });
}

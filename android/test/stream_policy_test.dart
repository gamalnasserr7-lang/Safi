import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/stream_policy.dart';

/// سياسة الرابط: android_vr/tv مفضّلين، web بديل، والرابط غير الصالح
/// مايتسلّمناش للمشغّل.
void main() {
  group('أصل الرابط من مجموعة العملاء', () {
    test('android_vr و tv مفضّلين', () {
      expect(originForClientSet('android_vr'), StreamOrigin.preferred);
      expect(originForClientSet('tv'), StreamOrigin.preferred);
      expect(originForClientSet('android_vr,tv'), StreamOrigin.preferred);
    });

    test('عيلة web كلها بديل', () {
      for (final set in <String>['web', 'web_safari', 'web_embedded', 'tv,web']) {
        expect(originForClientSet(set), StreamOrigin.fallback, reason: set);
      }
    });

    test('فاضي أو مجهول بيتحسب مفضّل مش بديل', () {
      // مش بنخفّض ثقة رابط لمجرد إننا مش عارفين أصله.
      expect(originForClientSet(''), StreamOrigin.preferred);
    });
  });

  group('الاختيار بين رابطين', () {
    test('المفضّل بيكسب حتى لو البديل جه الأول', () {
      final chosen = chooseStream(const <StreamCandidate>[
        StreamCandidate(url: 'https://web.example/v?sig=1', clientSet: 'web'),
        StreamCandidate(url: 'https://vr.example/v?sig=2', clientSet: 'android_vr,tv'),
      ]);
      expect(chosen?.url, 'https://vr.example/v?sig=2');
    });

    test('البديل بيتشغّل لما المفضّل رابطه مش صالح', () {
      final chosen = chooseStream(const <StreamCandidate>[
        StreamCandidate(url: '', clientSet: 'android_vr,tv'),
        StreamCandidate(url: 'file:///data/local/x.mp4', clientSet: 'android_vr,tv'),
        StreamCandidate(url: 'https://web.example/v?sig=1', clientSet: 'web'),
      ]);
      expect(chosen?.url, 'https://web.example/v?sig=1');
      expect(chosen?.origin, StreamOrigin.fallback);
    });

    test('مفيش ولا رابط صالح: مفيش اختيار', () {
      final chosen = chooseStream(const <StreamCandidate>[
        StreamCandidate(url: 'not a url', clientSet: 'android_vr,tv'),
        StreamCandidate(url: 'javascript:alert(1)', clientSet: 'web'),
        StreamCandidate(url: 'https://', clientSet: 'web'),
      ]);
      expect(chosen, isNull);
    });

    test('نفس الرابط من مصدرين: المفضّل هو اللي بيتحسب', () {
      final chosen = chooseStream(const <StreamCandidate>[
        StreamCandidate(url: 'https://x.example/v', clientSet: 'web'),
        StreamCandidate(url: 'https://x.example/v', clientSet: 'tv'),
      ]);
      expect(chosen?.origin, StreamOrigin.preferred);
      expect(chosen?.clientSet, 'tv');
    });
  });

  group('إعادة الاستخراج بعميل تاني', () {
    test('رابط من web: بنطلب المفضّل', () {
      expect(alternativeClientsFor('web'), preferredClients);
      expect(alternativeClientsFor('web_safari'), preferredClients);
    });

    test('رابط من المفضّل: بنطلب web', () {
      expect(alternativeClientsFor('android_vr,tv'), webClients);
      expect(alternativeClientsFor(''), webClients);
    });

    test('القوايم نفس اللي في المحرك', () {
      expect(preferredClients, 'android_vr,tv');
      expect(webClients, 'web');
    });
  });
}

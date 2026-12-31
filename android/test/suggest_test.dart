import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/suggest_service.dart';

void main() {
  group('المدخل', () {
    test('حرف واحد بيشغّل الاقتراحات', () {
      expect(minSuggestChars, 1);
      expect(suggestionCacheKey(' م '), 'م');
    });

    test('الروابط مابتجيبش اقتراحات', () {
      expect(looksLikeUrlInput('https://youtu.be/abc'), isTrue);
      expect(looksLikeUrlInput('http://x.com'), isTrue);
      expect(looksLikeUrlInput('www.tiktok.com/@a'), isTrue);
      expect(looksLikeUrlInput('youtu.be/abc'), isTrue);
      expect(looksLikeUrlInput('tiktok.com/@user/video/1'), isTrue);
    });

    test('الكلام العادي مش رابط، عربي أو إنجليزي', () {
      expect(looksLikeUrlInput('مح'), isFalse);
      expect(looksLikeUrlInput('cat'), isFalse);
      expect(looksLikeUrlInput('كيف أتعلم'), isFalse);
      expect(looksLikeUrlInput(''), isFalse);
    });

    test('الرابط بيتبني بمعاملات يوتيوب', () {
      final uri = suggestUri('قط', hl: 'ar', gl: 'EG');
      expect(uri.host, 'suggestqueries.google.com');
      expect(uri.queryParameters['client'], 'youtube');
      expect(uri.queryParameters['ds'], 'yt');
      expect(uri.queryParameters['hl'], 'ar');
      expect(uri.queryParameters['gl'], 'EG');
      expect(uri.queryParameters['q'], 'قط');
    });
  });

  group('تحليل الرد', () {
    test('JSON خام عربي', () {
      const body =
          '["مح",[["محمد رمضان",0,[512]],["محتوى تعليمي",0,[512]]],{"k":1}]';
      expect(parseSuggestions(body), <String>['محمد رمضان', 'محتوى تعليمي']);
    });

    test('رد XSSI (بادئة )]}\') عربي كمان', () {
      const body =
          ')]}\'\n["cat",[["cat tv",0,[512,433]],["cats meowing",0,[512]]],{"k":1}]';
      expect(parseSuggestions(body), <String>['cat tv', 'cats meowing']);
    });

    test('JSONP ملفوف', () {
      const body =
          'window.google.ac.h(["cat",[["cat videos",0,[512]]],{"k":1}])';
      expect(parseSuggestions(body), <String>['cat videos']);
    });

    test('الشكل القديم (نصوص مباشرة)', () {
      const body = '["cat",["cat","catalog"]]';
      expect(parseSuggestions(body), <String>['cat', 'catalog']);
    });

    test('رد تالف أو فاضي: قايمة فاضية مش استثناء', () {
      expect(parseSuggestions(''), isEmpty);
      expect(parseSuggestions('<html>'), isEmpty);
      expect(parseSuggestions('["x"]'), isEmpty);
      expect(parseSuggestions(')]}\''), isEmpty);
      expect(parseSuggestions('cb('), isEmpty);
    });

    test('مكرر ومسافات وفاضي بيتشالوا، والحد الأقصى ٨', () {
      final body = '["x",[["a",0],[" a ",0],["",0],["b",0]]]';
      expect(parseSuggestions(body), <String>['a', 'b']);
      final many = '["x",[${List.generate(20, (i) => '["s$i",0]').join(',')}]]';
      expect(parseSuggestions(many).length, maxSuggestions);
    });
  });

  group('العميل', () {
    test('الكاش: نفس الكلمة مرتين = طلب واحد', () async {
      var calls = 0;
      final client = SuggestClient(fetch: (uri) async {
        calls++;
        return '["cat",[["cat tv",0]]]';
      });
      expect(await client.suggest('cat'), <String>['cat tv']);
      expect(await client.suggest('  CAT '), <String>['cat tv']);
      expect(calls, 1);
    });

    test('الرد القديم مايكتبش فوق الأحدث', () async {
      final first = Completer<String?>();
      final second = Completer<String?>();
      final client = SuggestClient(fetch: (uri) {
        final q = uri.queryParameters['q'];
        return q == 'ca' ? first.future : second.future;
      });
      final older = client.suggest('ca');
      final newer = client.suggest('cat');
      second.complete('["cat",[["cat tv",0]]]');
      expect(await newer, <String>['cat tv']);
      // الرد القديم بيوصل بعد كده: لازم يترمي.
      first.complete('["ca",[["car",0]]]');
      expect(await older, isNull);
    });

    test('مهلة/فشل: مفيش اقتراحات ومفيش استثناء', () async {
      final client = SuggestClient(
        fetch: (uri) async => throw StateError('down'),
        timeout: const Duration(milliseconds: 10),
      );
      expect(await client.suggest('x'), isEmpty);
    });

    test('نص فاضي: مفيش طلب أصلاً', () async {
      var calls = 0;
      final client = SuggestClient(fetch: (uri) async {
        calls++;
        return '';
      });
      expect(await client.suggest('   '), isEmpty);
      expect(calls, 0);
    });

    test('الكاش محدود: الأقدم بيخرج', () async {
      final client = SuggestClient(
        cacheSize: 2,
        fetch: (uri) async => '["x",[["v-${uri.queryParameters['q']}",0]]]',
      );
      await client.suggest('a');
      await client.suggest('b');
      await client.suggest('c');
      var calls = 0;
      final counting = SuggestClient(
        cacheSize: 2,
        fetch: (uri) async {
          calls++;
          return '["x",[["v",0]]]';
        },
      );
      await counting.suggest('a');
      await counting.suggest('b');
      await counting.suggest('c');
      await counting.suggest('a');
      expect(calls, 4, reason: 'أ اتمسح من الكاش فاتطلب تاني');
    });
  });

  group('آخر عمليات البحث', () {
    test('فلترة بالكلمة، والحد الأقصى', () {
      const recent = <String>['قرآن', 'cat videos', 'مونتاج', 'cats'];
      expect(filterRecentSearches(recent, ''), recent);
      expect(filterRecentSearches(recent, 'cat'), <String>['cat videos', 'cats']);
      expect(filterRecentSearches(recent, 'ق'), <String>['قرآن']);
      expect(filterRecentSearches(recent, '', limit: 2), <String>['قرآن', 'cat videos']);
    });
  });
}

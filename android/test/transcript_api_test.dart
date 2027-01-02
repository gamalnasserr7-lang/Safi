import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/transcript_api.dart';

/// خدمة الترجمة: كل حالة ليها رد واضح، ومفيش استثناء بيطلع منها.
void main() {
  group('حارس 429', _rateGuardCases);
  TranscriptApi api(Future<TranscriptHttpResponse> Function(Uri) fetch) =>
      TranscriptApi(fetcher: fetch, timeout: const Duration(milliseconds: 50));

  test('قايمة اللغات بتتقرا زي ما هي، والتلقائي معلّم', () async {
    final service = api((uri) async {
      expect(uri.queryParameters['format'], 'json');
      expect(uri.queryParameters['url'], 'https://youtu.be/x');
      return const TranscriptHttpResponse(
        200,
        '{"availableLanguages":[{"languageCode":"en","label":"English","auto":false},'
        '{"languageCode":"en-auto","label":"English (auto)","auto":true}]}',
      );
    });
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.ok);
    expect(result.languages.length, 2);
    expect(result.languages.last.auto, isTrue);
    expect(result.languages.last.code, 'en-auto');
  });

  test('٢٠٠ بقايمة فاضية = مفيش ترجمة فعلًا', () async {
    final service = api((uri) async => const TranscriptHttpResponse(200, '{"availableLanguages":[]}'));
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.empty);
  });

  test('٥٠٢ مش «مفيش ترجمة»: فشل بيتقال', () async {
    final service = api((uri) async => const TranscriptHttpResponse(502, 'bad gateway'));
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.failed);
    expect(result.message, contains('502'));
  });

  test('مهلة: بترجع فشل بدل ما تعلّق', () async {
    final service = api((uri) => Completer<TranscriptHttpResponse>().future);
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.failed);
    expect(result.message, contains('الوقت'));
  });

  test('رد مش JSON بيتعامل كفشل', () async {
    final service = api((uri) async => const TranscriptHttpResponse(200, 'ok'));
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.failed);
  });

  test('ملف الترجمة لازم يكون فيه توقيت', () async {
    final good = api((uri) async {
      expect(uri.queryParameters['format'], 'vtt');
      expect(uri.queryParameters['lang'], 'en');
      return const TranscriptHttpResponse(200, 'WEBVTT\n\n00:00:01.000 --> 00:00:03.000\nhi\n');
    });
    final ok = await good.vtt('https://youtu.be/x', lang: 'en');
    expect(ok.status, TranscriptStatus.ok);
    expect(ok.vtt, contains('-->'));

    final bad = api((uri) async => const TranscriptHttpResponse(200, 'WEBVTT\n\n'));
    final none = await bad.vtt('https://youtu.be/x');
    expect(none.status, TranscriptStatus.failed);
  });

  test('من غير رابط: فشل فوري، مفيش نداء', () async {
    var calls = 0;
    final service = api((uri) async {
      calls++;
      return const TranscriptHttpResponse(200, '{}');
    });
    final result = await service.languages('   ');
    expect(result.status, TranscriptStatus.failed);
    expect(calls, 0);
  });

  test('خطأ جوّه رد ٢٠٠ بيتقال بكوده', () async {
    final service = api((uri) async => const TranscriptHttpResponse(200, '{"error":"CRAWL_HTTP_502"}'));
    final result = await service.languages('https://youtu.be/x');
    expect(result.status, TranscriptStatus.failed);
    expect(result.message, 'CRAWL_HTTP_502');
  });

  test('ملف vtt بيرجع خطأ الخدمة بدل «فاضي»', () async {
    final service = api((uri) async => const TranscriptHttpResponse(200, '{"error":"CRAWL_UNEXPECTED_CONTENT_TYPE"}'));
    final result = await service.vtt('https://youtu.be/x', lang: 'en');
    expect(result.status, TranscriptStatus.failed);
    expect(result.message, 'CRAWL_UNEXPECTED_CONTENT_TYPE');
  });

  test('الترجمة التلقائية: بيعيد بالكود الأساسي لما الأول ييجي فاضي', () async {
    var calls = 0;
    final service = api((uri) async {
      calls++;
      if (uri.queryParameters['lang'] == 'en-auto') {
        return const TranscriptHttpResponse(200, '');
      }
      return const TranscriptHttpResponse(200, 'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nx\n');
    });
    final result = await service.vtt('https://youtu.be/x', lang: 'en-auto');
    expect(result.status, TranscriptStatus.ok);
    expect(calls, 2);
  });

  test('«(auto)» في اسم اللغة بيتشال عشان مايتكررش', () async {
    final service = api((uri) async => const TranscriptHttpResponse(
          200,
          '{"availableLanguages":[{"languageCode":"en-auto","label":"English (auto-generated) (auto)","auto":true}]}',
        ));
    final result = await service.languages('https://youtu.be/x');
    expect(result.languages.single.label, 'English (auto-generated)');
    expect(result.languages.single.auto, isTrue);
  });

}

// حارس 429: التركة اللي ردّت «حد من الطلبات» مابنضربهاش تاني، وفيه هدنة
// قبل أي طلب جديد.
void _rateGuardCases() {
  test('التركة اللي ردّت 429 بتموت، والهدنة بتمنع الباقي', () {
    var now = DateTime(2026, 12, 30, 12, 0, 0);
    final guard = TranscriptRateGuard(
      cooldown: const Duration(seconds: 45),
      clock: () => now,
    );
    expect(guard.allow('v1:ar'), isTrue);
    guard.noteRateLimited('v1:ar');
    expect(guard.isDead('v1:ar'), isTrue);
    expect(guard.allow('v1:ar'), isFalse);
    // هدنة: تركة تانية برضه بتستنى شوية.
    expect(guard.allow('v2:ar'), isFalse);
    now = now.add(const Duration(seconds: 46));
    expect(guard.cooling, isFalse);
    expect(guard.allow('v2:ar'), isTrue);
    // التركة الميتة تفضل ميتة.
    expect(guard.allow('v1:ar'), isFalse);
  });

  test('رد ناجح بيشيل الهدنة', () {
    var now = DateTime(2026, 12, 30, 12, 0, 0);
    final guard = TranscriptRateGuard(clock: () => now);
    guard.noteRateLimited('a');
    expect(guard.cooling, isTrue);
    guard.noteSuccess();
    expect(guard.cooling, isFalse);
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/transcript_api.dart';

/// تصنيف فشل خدمة النص: 429 غير 5xx غير مهلة غير رد مشوه.
/// الحالة (`status`) زي ما هي، والسبب (`failure`) بيزيد التفصيل.
void main() {
  TranscriptApi apiWith(Future<TranscriptHttpResponse> Function(Uri) fetch) =>
      TranscriptApi(fetcher: fetch, timeout: const Duration(seconds: 2));

  group('تصنيف فشل قايمة اللغات', () {
    test('429 بيتعلّم «حد من الطلبات» مش فشل عام', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(429, ''));
      final result = await api.languages('https://youtu.be/x');
      expect(result.status, TranscriptStatus.failed);
      expect(result.failure, TranscriptFailure.rateLimited);
    });

    test('502 بيتعلّم «الخدمة واقعة»', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(502, 'bad gateway'));
      final result = await api.languages('https://youtu.be/x');
      expect(result.failure, TranscriptFailure.serverError);
    });

    test('403 بيتعلّم خطأ HTTP', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(403, ''));
      expect((await api.languages('https://youtu.be/x')).failure, TranscriptFailure.httpError);
    });

    test('صفحة HTML بتتعلّم «رد مشوه» مش «مفيش ترجمة»', () async {
      final api = apiWith((_) async =>
          const TranscriptHttpResponse(200, '<!DOCTYPE html><html>blocked</html>'));
      final result = await api.languages('https://youtu.be/x');
      expect(result.status, TranscriptStatus.failed);
      expect(result.failure, TranscriptFailure.malformed);
    });

    test('JSON مش مفهوم بيتعلّم «رد مشوه»', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(200, 'not json at all'));
      expect((await api.languages('https://youtu.be/x')).failure, TranscriptFailure.malformed);
    });

    test('قايمة فاضية إجابة نهائية: مفيش فشل', () async {
      final api = apiWith((_) async =>
          const TranscriptHttpResponse(200, '{"availableLanguages": []}'));
      final result = await api.languages('https://youtu.be/x');
      expect(result.status, TranscriptStatus.empty);
      expect(result.failure, TranscriptFailure.none);
    });

    test('مهلة بتتعلّم مهلة', () async {
      final api = apiWith((_) async {
        await Future<void>.delayed(const Duration(seconds: 5));
        return const TranscriptHttpResponse(200, '{}');
      });
      final result = await api.languages('https://youtu.be/x');
      expect(result.failure, TranscriptFailure.timedOut);
    });

    test('شبكة مقطوعة بتتعلّم شبكة', () async {
      final api = apiWith((_) async => throw const SocketExceptionLike());
      expect((await api.languages('https://youtu.be/x')).failure, TranscriptFailure.network);
    });
  });

  group('تصنيف فشل ملف الترجمة', () {
    test('ملف من غير سطر توقيت مش ترجمة', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(200, 'WEBVTT\n\n'));
      final result = await api.vtt('https://youtu.be/x', lang: 'en');
      expect(result.status, TranscriptStatus.failed);
      expect(result.failure, TranscriptFailure.malformed);
    });

    test('ملف ترجمة سليم بينجح', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(
            200,
            'WEBVTT\n\n00:00:01.000 --> 00:00:02.000\nhello\n',
          ));
      final result = await api.vtt('https://youtu.be/x', lang: 'en');
      expect(result.status, TranscriptStatus.ok);
      expect(result.failure, TranscriptFailure.none);
      expect(result.vtt, contains('hello'));
    });

    test('429 على الملف بيتعلّم «حد من الطلبات»', () async {
      final api = apiWith((_) async => const TranscriptHttpResponse(429, ''));
      final result = await api.vtt('https://youtu.be/x', lang: 'en');
      expect(result.failure, TranscriptFailure.rateLimited);
    });
  });
}

/// استثناء شبكة بسيط من غير dart:io في الاختبار.
class SocketExceptionLike implements Exception {
  const SocketExceptionLike();
}

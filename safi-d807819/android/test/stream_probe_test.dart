import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/stream_probe.dart';

/// تشخيص فشل المشغّل: الحالة والنوع والمضيف، من غير أي رابط في الأثر.
void main() {
  group('UrlFacts', () {
    test('رابط يوتيوب موقّع: المضيف والتوقيع والمدى', () {
      final facts = UrlFacts.of(
        'https://rr1---sn-x.googlevideo.com/videoplayback?expire=1790000000&sig=abc&range=0-100',
      );
      expect(facts.host, 'rr1---sn-x.googlevideo.com');
      expect(facts.signed, isTrue);
      expect(facts.ranged, isTrue);
    });

    test('رابط من غير توقيع ولا مدى', () {
      final facts = UrlFacts.of('https://example.com/video.mp4');
      expect(facts.host, 'example.com');
      expect(facts.signed, isFalse);
      expect(facts.ranged, isFalse);
    });

    test('نص مش رابط: مضيف فاضي، ومفيش انهيار', () {
      final facts = UrlFacts.of('not a url');
      expect(facts.host, '-');
      expect(facts.signed, isFalse);
    });
  });

  group('exoErrorCode', () {
    test('اسم الكود ورقمه لما يكونوا في الرسالة', () {
      expect(
        exoErrorCode('VideoError: ERROR_CODE_IO_BAD_HTTP_STATUS errorCode=2004'),
        'ERROR_CODE_IO_BAD_HTTP_STATUS(2004)',
      );
    });

    test('اسم بس', () {
      expect(
        exoErrorCode('... ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED ...'),
        'ERROR_CODE_PARSING_CONTAINER_UNSUPPORTED',
      );
    });

    test('الرسالة اللي media3 بيبعتها فعلًا مافيهاش كود: null', () {
      // PlaybackException.getMessage() وبس: ده اللي بيوصل في الإصدار الحالي.
      expect(
        exoErrorCode('Video player had error '
            'androidx.media3.exoplayer.ExoPlaybackException: Source error'),
        isNull,
      );
    });
  });

  group('httpStatusFrom', () {
    test('Response code', () {
      expect(httpStatusFrom('InvalidResponseCodeException: Response code: 403'), 403);
    });
    test('HTTP', () {
      expect(httpStatusFrom('Server returned HTTP 410 for url'), 410);
    });
    test('مفيش حالة: null', () {
      expect(httpStatusFrom('Source error'), isNull);
      expect(httpStatusFrom(null), isNull);
    });
  });

  group('الرسالة في الأثر', () {
    test('الرابط بيتشال والرسالة بتتقص', () {
      final text = describePlayerError(
        PlatformException(
          code: 'VideoError',
          message: 'Video player had error '
              'https://rr1---sn-x.googlevideo.com/videoplayback?expire=1&sig=SECRET',
        ),
      );
      expect(text, contains('VideoError'));
      expect(text, contains('<url>'));
      expect(text, isNot(contains('SECRET')));
      expect(text, isNot(contains('googlevideo')));
    });

    test('redactText بيقص عند الحد', () {
      final long = 'x' * 400;
      expect(redactText(long).length, lessThanOrEqualTo(161));
    });
  });

  test('حقول التشخيص: الحالة والنوع والمضيف، ومفيش رابط', () {
    const result = StreamProbeResult(
      status: 403,
      type: 'text/html',
      bytes: 0,
      read: 0,
      ms: 412,
      host: 'rr1---sn-x.googlevideo.com',
      signed: true,
      ranged: true,
    );
    final fields = result.fields();
    expect(fields['probe'], '403');
    expect(fields['type'], 'text/html');
    expect(fields['host'], 'rr1---sn-x.googlevideo.com');
    expect(fields['sig'], '1');
    expect(fields['range'], '1');
    expect(fields.values.join(' '), isNot(contains('http')));
  });

  test('مفيش رد خالص: probe=no_response', () {
    const result = StreamProbeResult(
      status: 0,
      type: '',
      bytes: 0,
      read: 0,
      ms: 4000,
      host: 'example.com',
      signed: false,
      ranged: false,
      error: 'SocketTimeoutException',
    );
    expect(result.fields()['probe'], 'no_response');
    expect(result.fields()['probeError'], 'SocketTimeoutException');
  });
}

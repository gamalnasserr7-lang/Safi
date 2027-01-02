import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/services/youtube_links.dart';

Map<String, dynamic> _payload() => <String, dynamic>{
      'title': 'فيديو',
      'uploader': 'قناة',
      'source': 'youtube',
      'durationSeconds': 100,
      'formats': <Map<String, dynamic>>[
        {
          'id': 'v1',
          'label': '720p',
          'sub': '720p · 20 م.ب',
          'kind': 'video',
          'height': 720,
          'sizeBytes': 20000000,
          'formatId': 'v1',
        },
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/ytdlp');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late int calls;
  late List<String> urls;
  setUp(() {
    calls = 0;
    urls = <String>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method != 'probe') return null;
      calls++;
      urls.add((call.arguments as Map)['url'] as String);
      return _payload();
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
  });

  test('نفس الرابط بيتقرا مرة واحدة بس من المحرك', () async {
    final service = YtdlpService();
    final first = await service.probe('https://youtu.be/abc123def45');
    final second = await service.probe('https://youtu.be/abc123def45');
    final other = await service.probe('https://youtu.be/xyz987qrs65');

    expect(calls, 2, reason: 'نداء واحد للرابط الأول ونداء للتاني');
    expect(first.formats.length, 1);
    expect(identical(first, second), isTrue, reason: 'نفس الكائن من الكاش');
    expect(other.formats.length, 1);
  });

  test('لينك المشاركة ولينك المشاهدة لنفس الفيديو = مدخل واحد في الكاش', () async {
    final service = YtdlpService();
    await service.probe('https://youtu.be/erjMgola4fQ?si=abc123');
    await service.probe('https://www.youtube.com/watch?v=erjMgola4fQ');
    await service.probe('https://m.youtube.com/watch?feature=share&v=erjMgola4fQ&t=30');
    await service.probe('https://www.youtube.com/shorts/erjMgola4fQ');

    expect(calls, 1, reason: 'أربع أشكال لنفس الفيديو = نداء واحد بس');
    expect(urls, <String>['https://www.youtube.com/watch?v=erjMgola4fQ'],
        reason: 'المحرك شاف شكل واحد ثابت، مرة واحدة');
  });

  test('المفتاح بيرجع معرّف الفيديو في كل أشكاله', () {
    const id = 'erjMgola4fQ';
    for (final link in <String>[
      'https://youtu.be/$id',
      'https://youtu.be/$id?si=x',
      'https://www.youtube.com/watch?v=$id',
      'https://youtube.com/watch?v=$id&list=PL123',
      'https://m.youtube.com/watch?v=$id',
      'https://www.youtube.com/shorts/$id',
      'https://www.youtube.com/embed/$id',
      'https://www.youtube.com/live/$id',
      'https://music.youtube.com/watch?v=$id',
      'youtu.be/$id',
    ]) {
      expect(probeCacheKey(link), 'yt:$id', reason: link);
    }
    expect(probeCacheKey('https://vimeo.com/12345'), 'url:https://vimeo.com/12345');
    expect(probeTargetUrl('https://youtu.be/erjMgola4fQ?si=x'),
        'https://www.youtube.com/watch?v=erjMgola4fQ');
    expect(probeTargetUrl('https://vimeo.com/12345'), 'https://vimeo.com/12345');
    expect(youtubeVideoId('https://www.youtube.com/@handle'), isNull);
    expect(youtubeVideoId('https://www.youtube.com/playlist?list=PL123'), isNull);
  });

  test('الكاش بينتهي بعد مدته فبنسأل المحرك تاني', () async {
    var now = DateTime(2026, 12, 28, 6, 0);
    final service = YtdlpService(clock: () => now);
    await service.probe('https://youtu.be/erjMgola4fQ');
    now = now.add(const Duration(minutes: 29));
    await service.probe('https://www.youtube.com/watch?v=erjMgola4fQ');
    expect(calls, 1, reason: 'جوه المدة: نفس المدخل');

    now = now.add(const Duration(minutes: 2));
    await service.probe('https://youtu.be/erjMgola4fQ');
    expect(calls, 2, reason: 'بعد ٣١ دقيقة: المدخل بقى قديم');
  });

  test('فيديو تاني = نداء تاني', () async {
    final service = YtdlpService();
    await service.probe('https://youtu.be/erjMgola4fQ');
    await service.probe('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    expect(calls, 2);
  });
}

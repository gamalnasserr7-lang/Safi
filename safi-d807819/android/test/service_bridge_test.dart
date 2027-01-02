import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// الجسر بين المحرك والواجهة: نفس شكل الرد اللي الكوتلن بيبعته، من غير جهاز.
/// الرد تحت مبني على استخراج حقيقي (dQw4w9WgXcQ): ٥ لغات منشورة و١٦٠ تلقائية.
Map<String, dynamic> _probePayload() => <String, dynamic>{
      'title': 'Rick Astley - Never Gonna Give You Up (Official Video)',
      'uploader': 'Rick Astley',
      'source': 'youtube',
      'durationSeconds': 213,
      'thumbnailUrl': 'https://i.ytimg.com/vi/dQw4w9WgXcQ/hq720.jpg',
      'limited': false,
      'client': 'android_vr',
      'formats': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '137',
          'label': '1080p',
          'sub': 'MP4',
          'kind': 'video',
          'height': 1080,
          'formatId': '137',
          'sizeBytes': 25200000,
        },
        <String, dynamic>{
          'id': '140',
          'label': 'صوت',
          'sub': 'M4A',
          'kind': 'audio',
          'audioQuality': '128kbps',
          'formatId': '140',
          'sizeBytes': 3400000,
        },
      ],
      'subtitles': <Map<String, dynamic>>[
        <String, dynamic>{
          'code': 'ar',
          'name': 'Arabic',
          'auto': true,
          'url': 'https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=ar',
        },
        <String, dynamic>{
          'code': 'en',
          'name': 'English',
          'auto': false,
          'url': 'https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=en',
        },
        <String, dynamic>{
          'code': 'de-DE',
          'name': 'German (Germany)',
          'auto': true,
          'url': 'https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=de',
        },
      ],
    };

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/ytdlp');
  var calls = 0;

  setUp(() {
    calls = 0;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      calls++;
      if (call.method == 'probe') return _probePayload();
      if (call.method == 'search') {
        return <String, dynamic>{
          'ok': true,
          'results': <Map<String, dynamic>>[
            <String, dynamic>{
              'id': 'nq6kaMYdJhQ',
              'title': 'طريقة عمل القهوة',
              'duration': 225,
              'uploader': 'قناة طبخ',
              'thumbnail': 'https://i.ytimg.com/vi/nq6kaMYdJhQ/hq720.jpg',
              'url': 'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
            },
          ],
          'error': null,
        };
      }
      return null;
    });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('رد الفحص بيدخل الواجهة بلغاته وجوداته', () async {
    final service = YtdlpService();
    final media = await service.probe('https://www.youtube.com/watch?v=dQw4w9WgXcQ');

    expect(media.title, contains('Rick Astley'));
    expect(media.durationSeconds, 213);
    expect(media.formats.length, 2);
    expect(media.formats.first.kind, FormatKind.video);
    expect(media.formats.last.kind, FormatKind.audio);

    // الترجمة: العربي الأول، والتلقائي معلّم، والاسم بيتكتب بالعربي.
    expect(media.subtitles.map((track) => track.code).toList(), <String>['ar', 'en', 'de-DE']);
    expect(media.subtitles.first.auto, isTrue);
    expect(media.subtitles[1].auto, isFalse);
    expect(media.subtitles.first.label, 'العربية · تلقائي');
    expect(media.subtitles[2].label, 'الألمانية · تلقائي');
    expect(media.subtitles.every((track) => track.url != null), isTrue);
  });

  test('نفس الرابط بيتقرا من الكاش من غير نداء تاني للمحرك', () async {
    final service = YtdlpService();
    await service.probe('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    await service.probe('https://www.youtube.com/watch?v=dQw4w9WgXcQ');
    expect(calls, 1);
  });

  test('البحث بيرجّع نتايج مقروءة، والفاضي بيرجّع قايمة فاضية', () async {
    final service = YtdlpService();
    final results = await service.search('قهوة');
    expect(results.length, 1);
    expect(results.first.title, 'طريقة عمل القهوة');
    expect(results.first.durationSeconds, 225);

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'search') {
        return <String, dynamic>{'ok': true, 'results': <Map<String, dynamic>>[], 'error': null};
      }
      return null;
    });
    expect(await service.search('qzxwv'), isEmpty);
  });
}

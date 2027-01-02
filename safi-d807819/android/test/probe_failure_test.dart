import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/youtube_links.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// ضغطة على نتيجة والاستخراج بيفشل: لازم تطلع رسالة واحدة مفهومة، والفشل
/// مايتخزّنش في الكاش عشان المحاولة التانية تشتغل.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('safi/ytdlp');

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handler);
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null));
  }

  test('خطأ من المحرك بيوصل كرسالة واحدة، مش crash', () async {
    mock((call) async => throw PlatformException(code: 'ENGINE', message: 'الفيديو مش متاح في بلدك.'));
    final service = YtdlpService();
    await expectLater(
      service.probe('https://www.youtube.com/watch?v=x'),
      throwsA(isA<YtdlpUnavailable>().having((e) => e.message, 'message', 'الفيديو مش متاح في بلدك.')),
    );
  });

  test('تأكيد البوت على الاستخراج بيتحوّل لنفس السطر الموحّد', () async {
    mock((call) async => throw PlatformException(
        code: 'ENGINE',
        message: 'ERROR: [youtube] x: Sign in to confirm you\u2019re not a bot. Use --cookies-from-browser'));
    final service = YtdlpService();
    String? shown;
    try {
      await service.probe('https://www.youtube.com/watch?v=x');
    } on YtdlpUnavailable catch (error) {
      shown = botChallengeMessage(error.message) ?? error.message;
    }
    expect(shown, contains('تأكيد إنك مش بوت'));
    expect(shown, contains('VPN'));
  });

  test('رد فاضي من المحرك مش بيعدّي كنجاح', () async {
    mock((call) async => null);
    final service = YtdlpService();
    await expectLater(
      service.probe('https://www.youtube.com/watch?v=y'),
      throwsA(isA<YtdlpUnavailable>()),
    );
  });

  test('فشل الاستخراج مايتخزّنش: المحاولة التانية بتسأل المحرك تاني', () async {
    var calls = 0;
    mock((call) async {
      calls++;
      if (calls == 1) throw PlatformException(code: 'ENGINE', message: 'مفيش نت.');
      return <String, dynamic>{
        'title': 'فيديو',
        'uploader': 'قناة',
        'source': 'youtube',
        'durationSeconds': 60,
        'formats': <Map<String, dynamic>>[
          <String, dynamic>{'id': '22', 'label': '720p', 'sub': 'MP4', 'kind': 'video', 'formatId': '22'},
        ],
        'subtitles': <Map<String, dynamic>>[],
      };
    });
    final service = YtdlpService();
    await expectLater(
      service.probe('https://www.youtube.com/watch?v=z'),
      throwsA(isA<YtdlpUnavailable>()),
    );
    final media = await service.probe('https://www.youtube.com/watch?v=z');
    expect(media.title, 'فيديو');
    expect(calls, 2);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/play_trace.dart';
import 'package:safi_app/services/reconnect.dart';
import 'package:safi_app/services/url_validator.dart';

/// مشغّل مزيّف بسيط: بنتحكم في الفشل، وبنعرف الرابط اللي اتبني عليه.
class FakeHandle implements PlaybackHandle {
  FakeHandle({this.failInitialize = false, this.tag = ''});

  bool failInitialize;
  final String tag;
  int initializeCalls = 0;
  int disposeCalls = 0;

  @override
  Duration position = const Duration(seconds: 42);
  @override
  bool isPlaying = true;
  @override
  double speed = 1.25;
  @override
  double volume = 0.8;

  @override
  Future<void> initialize() async {
    initializeCalls++;
    if (failInitialize) throw Exception('410 Gone');
  }

  @override
  Future<void> seekTo(Duration position) async {
    this.position = position;
  }

  @override
  Future<void> play() async {
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    isPlaying = false;
  }

  @override
  Future<void> setSpeed(double value) async {
    speed = value;
  }

  @override
  Future<void> setVolume(double value) async {
    volume = value;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
  }
}

Future<void> instantSleep(Duration _) async {}

void main() {
  setUp(() => PlayTrace.instance.clear());

  group('تحديث رابط التشغيل', () {
    test('رابط منتهي: بيتجاب رابط جديد والمشغّل بيتبني عليه', () async {
      final old = FakeHandle();
      var refreshes = 0;
      final builtOn = <String>[];
      final fresh = FakeHandle();

      final runner = ReconnectRunner(
        factory: () {
          builtOn.add('old');
          return FakeHandle();
        },
        factoryForUrl: (url) {
          builtOn.add(url);
          return () => fresh;
        },
        refreshUrl: () async {
          refreshes++;
          return 'https://rr1.example/fresh?sig=new';
        },
        current: () => old,
        adopt: (handle) {},
        attempts: 3,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      final ok = await runner.run(reason: PlaybackFailure.urlExpired);

      expect(ok, isTrue);
      expect(refreshes, 1, reason: 'تحديث واحد بس');
      expect(builtOn, <String>['https://rr1.example/fresh?sig=new'],
          reason: 'الرابط الميت مااتعادش استخدامه');
      expect(fresh.initializeCalls, 1);
      expect(fresh.position, const Duration(seconds: 42), reason: 'الموضع اتحفظ');
      expect(fresh.speed, 1.25);
      expect(fresh.volume, 0.8);
      expect(old.disposeCalls, 1);
      expect(PlayTrace.instance.text(), contains('RECONNECT_REFRESHED_URL'));
    });

    test('خطأ HTTP (403) بيعمل نفس الحاجة', () async {
      final old = FakeHandle();
      var refreshes = 0;
      final runner = ReconnectRunner(
        factory: () => FakeHandle(failInitialize: true),
        factoryForUrl: (_) => FakeHandle.new,
        refreshUrl: () async {
          refreshes++;
          return 'https://rr1.example/fresh';
        },
        current: () => old,
        adopt: (handle) {},
        attempts: 2,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      final ok = await runner.run(reason: PlaybackFailure.httpError);

      expect(ok, isTrue);
      expect(refreshes, 1);
    });

    test('مفيش رابط جديد: محاولة واحدة على الرابط القديم وبعدها توقف', () async {
      final old = FakeHandle();
      var refreshes = 0;
      var factoryCalls = 0;
      final runner = ReconnectRunner(
        factory: () {
          factoryCalls++;
          return FakeHandle(failInitialize: true);
        },
        factoryForUrl: (_) => FakeHandle.new,
        refreshUrl: () async {
          refreshes++;
          return null;
        },
        current: () => old,
        adopt: (handle) {},
        attempts: 5,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      final ok = await runner.run(reason: PlaybackFailure.urlExpired);

      expect(ok, isFalse);
      expect(refreshes, 1);
      expect(factoryCalls, 1, reason: 'مش ٥ محاولات على رابط ميت');
      expect(old.disposeCalls, 0, reason: 'القديم مابيتسابش من غير بديل');
      expect(PlayTrace.instance.text(), contains('RECONNECT_REFRESH_FAILED'));
    });

    test('فشل شبكة: مابيطلبش رابط جديد أصلًا', () async {
      final old = FakeHandle();
      var refreshes = 0;
      final runner = ReconnectRunner(
        factory: () => FakeHandle(),
        factoryForUrl: (_) => FakeHandle.new,
        refreshUrl: () async {
          refreshes++;
          return 'https://rr1.example/fresh';
        },
        current: () => old,
        adopt: (handle) {},
        attempts: 2,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      final ok = await runner.run(reason: PlaybackFailure.network);

      expect(ok, isTrue);
      expect(refreshes, 0, reason: 'الشبكة مش مشكلة رابط');
    });

    test('سقف التحديث: واحد للجلسة، وبيرجع بعد إبطال الشاشة', () async {
      final old = FakeHandle();
      var refreshes = 0;
      final runner = ReconnectRunner(
        factory: () => FakeHandle(),
        factoryForUrl: (_) => FakeHandle.new,
        refreshUrl: () async {
          refreshes++;
          return 'https://rr1.example/fresh';
        },
        current: () => old,
        adopt: (handle) {},
        attempts: 2,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      await runner.run(reason: PlaybackFailure.urlExpired);
      await runner.run(reason: PlaybackFailure.urlExpired);
      expect(refreshes, 1, reason: 'مش استخراج لا نهائي');

      runner.invalidate();
      await runner.run(reason: PlaybackFailure.urlExpired);
      expect(refreshes, 2);
    });

    test('من غير refreshUrl السلوك القديم زي ما هو', () async {
      final old = FakeHandle();
      final runner = ReconnectRunner(
        factory: () => FakeHandle(),
        current: () => old,
        adopt: (handle) {},
        attempts: 2,
        delay: Duration.zero,
        sleep: instantSleep,
      );

      final ok = await runner.run(reason: PlaybackFailure.urlExpired);

      expect(ok, isTrue);
      expect(PlayTrace.instance.text(), isNot(contains('RECONNECT_REFRESHED_URL')));
    });
  });

  group('رابط التشغيل الصالح', () {
    test('http/https بمضيف مقبولين', () {
      expect(UrlValidator.isPlayableStream('https://rr1.example/v?x=1'), isTrue);
      expect(UrlValidator.isPlayableStream('http://1.2.3.4:8080/a.mp4'), isTrue);
    });

    test('فاضي أو سكيم غريب أو من غير مضيف مرفوض', () {
      expect(UrlValidator.isPlayableStream(null), isFalse);
      expect(UrlValidator.isPlayableStream(''), isFalse);
      expect(UrlValidator.isPlayableStream('file:///data/x.mp4'), isFalse);
      expect(UrlValidator.isPlayableStream('javascript:alert(1)'), isFalse);
      expect(UrlValidator.isPlayableStream('https://'), isFalse);
      expect(UrlValidator.isPlayableStream('not a url'), isFalse);
    });
  });
}

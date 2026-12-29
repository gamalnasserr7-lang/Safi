import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/play_trace.dart';
import 'package:safi_app/services/reconnect.dart';

/// مشغّل مزيّف: بنتحكم في كل خطوة، وبنعدّ التخلص منه.
class FakeHandle implements PlaybackHandle {
  FakeHandle({
    this.failInitialize = false,
    this.failSeek = false,
    this.failPlay = false,
    this.failMessage = 'SocketException: Connection closed',
    this.position = Duration.zero,
    this.isPlaying = false,
    this.speed = 1.0,
    this.volume = 1.0,
  });

  bool failInitialize;
  bool failSeek;
  bool failPlay;
  String failMessage;
  @override
  Duration position;
  @override
  bool isPlaying;
  @override
  double speed;
  @override
  double volume;

  int initializeCalls = 0;
  int seekCalls = 0;
  int playCalls = 0;
  int pauseCalls = 0;
  int disposeCalls = 0;
  Duration? seekedTo;
  bool disposed = false;

  void _maybeFail(bool condition) {
    if (condition) throw Exception(failMessage);
  }

  @override
  Future<void> initialize() async {
    initializeCalls++;
    _maybeFail(failInitialize);
  }

  @override
  Future<void> seekTo(Duration position) async {
    seekCalls++;
    _maybeFail(failSeek);
    seekedTo = position;
  }

  @override
  Future<void> play() async {
    playCalls++;
    _maybeFail(failPlay);
    isPlaying = true;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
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
    disposed = true;
  }
}

/// ساعة مزيّفة: النوم مابيستناش فعلًا.
Future<void> instantSleep(Duration _) async {}

void main() {
  setUp(() => PlayTrace.instance.clear());

  ReconnectRunner runnerFor(
    FakeHandle? current,
    List<FakeHandle> created, {
    bool Function()? isAlive,
    int attempts = 3,
  }) {
    return ReconnectRunner(
      factory: () {
        final handle = created.removeAt(0);
        return handle;
      },
      current: () => current,
      adopt: (handle) {},
      attempts: attempts,
      delay: Duration.zero,
      sleep: instantSleep,
      isAlive: isAlive,
    );
  }

  test('محاولة واحدة بس: ثلاث نداءات متزامنة مابيعملوش تلات مشغّلات', () async {
    final old = FakeHandle(position: const Duration(seconds: 30), isPlaying: true);
    final fresh = FakeHandle();
    final created = <FakeHandle>[fresh];
    final runner = runnerFor(old, created);

    final results = await Future.wait(<Future<bool>>[runner.run(), runner.run(), runner.run()]);

    expect(results, <bool>[true, true, true]);
    expect(fresh.initializeCalls, 1);
    expect(fresh.disposeCalls, 0);
    expect(old.disposeCalls, 1, reason: 'القديم بيتخلص منه بعد التبديل');
    expect(created, isEmpty, reason: 'مفيش مشغّل زيادة اتعمل');
  });

  test('فشل التهيئة: النسخة الجديدة بتتخلص والقديم بيفضل', () async {
    final old = FakeHandle(position: const Duration(seconds: 12), isPlaying: true);
    final created = <FakeHandle>[FakeHandle(failInitialize: true), FakeHandle(failInitialize: true), FakeHandle(failInitialize: true)];
    final runner = runnerFor(old, created);

    final ok = await runner.run();

    expect(ok, isFalse);
    expect(old.disposeCalls, 0, reason: 'القديم مابيتسابش من غير بديل');
    expect(created, isEmpty);
    expect(PlayTrace.instance.text(), contains('RECONNECT_EXHAUSTED'));
  });

  test('فشل التمرير: النسخة الجديدة بتتخلص فورًا', () async {
    final old = FakeHandle(position: const Duration(seconds: 5));
    final bad = FakeHandle(failSeek: true);
    final created = <FakeHandle>[bad];
    final runner = runnerFor(old, created, attempts: 1);

    final ok = await runner.run();

    expect(ok, isFalse);
    expect(bad.disposeCalls, 1);
    expect(bad.playCalls, 0, reason: 'مااتشغّلش قبل ما يثبت إنه جاهز');
  });

  test('إبطال قبل ما تتعمل نسخة: مفيش نسخة بتتعمل أصلًا', () async {
    final old = FakeHandle(position: const Duration(seconds: 40), isPlaying: true);
    final created = <FakeHandle>[FakeHandle()];
    var alive = true;
    final runner = runnerFor(old, created, isAlive: () => alive);
    final pending = runner.run();
    // الشاشة اتقفلت قبل أول نوم.
    alive = false;
    runner.invalidate();
    final ok = await pending;

    expect(ok, isFalse);
    expect(created.length, 1, reason: 'النسخة ماتعملتش');
    expect(old.disposeCalls, 0);
  });

  test('إبطال بعد ما النسخة اتعملت: بتتخلص ومابتنزلش على الشاشة', () async {
    final old = FakeHandle(position: const Duration(seconds: 40), isPlaying: true);
    late ReconnectRunner runner;
    late FakeHandle fresh;
    fresh = FakeHandle();
    var alive = true;
    PlaybackHandle? adopted;
    runner = ReconnectRunner(
      factory: () {
        // في نص التهيئة الشاشة بتتقفل.
        alive = false;
        runner.invalidate();
        return fresh;
      },
      current: () => old,
      adopt: (handle) => adopted = handle,
      attempts: 2,
      delay: Duration.zero,
      sleep: instantSleep,
      isAlive: () => alive,
    );

    final ok = await runner.run();

    expect(ok, isFalse);
    expect(adopted, isNull);
    expect(fresh.disposeCalls, 1);
    expect(fresh.playCalls, 0);
    expect(old.disposeCalls, 0);
  });

  test('النجاح بيرجّع الموضع والسرعة والصوت، ومابيشغّلش لو كان واقف', () async {
    final old = FakeHandle(
      position: const Duration(seconds: 75),
      isPlaying: false,
      speed: 1.5,
      volume: 0.4,
    );
    final fresh = FakeHandle();
    final created = <FakeHandle>[fresh];
    PlaybackHandle? adopted;
    final runner = ReconnectRunner(
      factory: () {
        return created.removeAt(0);
      },
      current: () => old,
      adopt: (handle) => adopted = handle,
      attempts: 2,
      delay: Duration.zero,
      sleep: instantSleep,
    );

    final ok = await runner.run();

    expect(ok, isTrue);
    expect(adopted, same(fresh));
    expect(fresh.seekedTo, const Duration(seconds: 75));
    expect(fresh.speed, 1.5);
    expect(fresh.volume, 0.4);
    expect(fresh.playCalls, 0, reason: 'كان واقف باختيار المستخدم، فمايتشغّلش لوحده');
    expect(PlayTrace.instance.text(), contains('RECONNECT_SUCCESS'));
  });

  test('كان شغّال: بيرجع يشتغل من نفس الموضع', () async {
    final old = FakeHandle(position: const Duration(seconds: 9), isPlaying: true);
    final fresh = FakeHandle();
    final created = <FakeHandle>[fresh];
    final runner = runnerFor(old, created);

    await runner.run();

    expect(fresh.playCalls, 1);
    expect(fresh.seekedTo, const Duration(seconds: 9));
  });

  test('فشل الشبكة بيتسجّل كخطأ شبكة وبيحاول تاني', () async {
    final old = FakeHandle(position: Duration.zero, isPlaying: true);
    final created = <FakeHandle>[
      FakeHandle(failInitialize: true, failMessage: 'SocketException: Failed host lookup'),
      FakeHandle(),
    ];
    final runner = runnerFor(old, created, attempts: 2);

    final ok = await runner.run();

    expect(ok, isTrue);
    expect(PlayTrace.instance.text(), contains('RECONNECT_NETWORK_ERROR'));
  });

  test('رابط انتهى (403) مابيعيدش المحاولة ١٥ مرة', () async {
    final old = FakeHandle(position: Duration.zero, isPlaying: true);
    final created = <FakeHandle>[
      FakeHandle(failInitialize: true, failMessage: 'HttpDataSourceException: 403 Forbidden'),
      FakeHandle(),
    ];
    final runner = runnerFor(old, created, attempts: 5);

    final ok = await runner.run();

    expect(ok, isFalse);
    expect(created.length, 1, reason: 'المحاولة التانية ماتعملتش أصلًا');
    expect(PlayTrace.instance.text(), contains('RECONNECT_URL_EXPIRED'));
    expect(PlayTrace.instance.text(), contains('RECONNECT_EXHAUSTED'));
  });

  test('تصنيف الأخطاء: مش كل خطأ شبكة', () {
    expect(classifyPlaybackError('SocketException: Connection refused'), PlaybackFailure.network);
    expect(classifyPlaybackError('HttpDataSourceException: 410 Gone'), PlaybackFailure.urlExpired);
    expect(classifyPlaybackError('Unsupported codec: av01'), PlaybackFailure.unsupported);
    expect(classifyPlaybackError('HttpDataSourceException: response code 500'), PlaybackFailure.httpError);
    expect(classifyPlaybackError(StateError('حاجة غريبة')), PlaybackFailure.unknown);
  });

  test('سبب الخطأ بيتسمّى: kind=unknown مايفضلش بلا سبب', () {
    // الرسالة اللي media3 بيبعتها فعلًا: مفيش كود ولا حالة، فالتصنيف العام
    // unknown — والسبب لازم يتكتب جنبه.
    final exo = PlatformException(
      code: 'VideoError',
      message: 'Video player had error '
          'androidx.media3.exoplayer.ExoPlaybackException: Source error',
    );
    expect(classifyPlaybackError(exo), PlaybackFailure.unknown);
    expect(playbackErrorReason(exo), 'source_error');
    expect(playbackErrorReason(TimeoutException('x')), 'timeout');
    expect(playbackErrorReason('Remote error'), 'remote');
    expect(playbackErrorReason('Unexpected runtime error'), 'unexpected');
    expect(playbackErrorReason('InvalidResponseCodeException: Response code: 403'), 'io_http');
    expect(playbackErrorReason(StateError('حاجة غريبة')), 'other');
  });
}

import 'dart:async';

import 'package:flutter/services.dart';

import 'play_trace.dart';
import 'stream_probe.dart';

/// واجهة المشغّل اللي إعادة الاتصال محتاجاها.
///
/// الفصل ده مقصود: منطق إعادة الاتصال (محاولة واحدة شغّالة، ملكية المشغّل،
/// التخلص من النسخة اليتيمة) بيتختبر من غير `video_player` ومن غير جهاز.
abstract class PlaybackHandle {
  Future<void> initialize();
  Future<void> seekTo(Duration position);
  Future<void> play();
  Future<void> pause();
  Future<void> setSpeed(double speed);
  Future<void> setVolume(double volume);
  Future<void> dispose();
  Duration get position;
  bool get isPlaying;
  double get speed;
  double get volume;
}

typedef PlaybackFactory = PlaybackHandle Function();

/// نوع الفشل: اللي بيتصلّح لوحده (شبكة) واللي مايتصلّحش بإعادة المحاولة
/// (رابط انتهى، صيغة مش مدعومة).
enum PlaybackFailure { network, httpError, urlExpired, unsupported, unknown }

/// تصنيف خطأ المشغّل من الكود/الرسالة اللي وصلت.
///
/// ده تصنيف نصّي مبني على اللي `video_player` و`ExoPlayer` بيبعتوه فعلًا:
/// `PlatformException(code: VideoError, message: ...)` أو رسالة فيها كود HTTP.
/// أي حالة مش معروفة بترجع [PlaybackFailure.unknown]، مش شبكة.
PlaybackFailure classifyPlaybackError(Object error) {
  final parts = <String>[];
  if (error is PlatformException) {
    parts.add(error.code);
    if (error.message != null) parts.add(error.message!);
  } else {
    parts.add(error.toString());
  }
  final text = parts.join(' ').toLowerCase();
  if (text.contains('410') ||
      text.contains('gone') ||
      text.contains('expired') ||
      text.contains('403') ||
      text.contains('forbidden')) {
    return PlaybackFailure.urlExpired;
  }
  if (text.contains('404') || text.contains('http') || text.contains('response code')) {
    return PlaybackFailure.httpError;
  }
  if (text.contains('unsupported') ||
      text.contains('codec') ||
      text.contains('decoder') ||
      text.contains('format')) {
    return PlaybackFailure.unsupported;
  }
  if (text.contains('socket') ||
      text.contains('host lookup') ||
      text.contains('connection') ||
      text.contains('network') ||
      text.contains('timed out') ||
      text.contains('timeout') ||
      text.contains('unreachable')) {
    return PlaybackFailure.network;
  }
  return PlaybackFailure.unknown;
}

/// نص الخطأ الخام اللي التصنيف بيقراه (كود + رسالة).
String _errorText(Object error) {
  if (error is PlatformException) {
    return '${error.code} ${error.message ?? ''}';
  }
  return error.toString();
}

/// سبب قصير مقروء لخطأ المشغّل: `timeout` / `source_error` /
/// `unexpected` / `remote` / `io` / `platform` / `other`.
///
/// ليه: `kind=unknown` في التقرير كان بيوصف التصنيف العام ومابيقولش السبب،
/// والسبب هو اللي بيحدد الإصلاح. الرسالة اللي `video_player` بيبعتها هي
/// `PlaybackException.getMessage()` وبس، وقيمها المعروفة من media3:
/// Source error / Unexpected runtime error / Remote error.
String playbackErrorReason(Object error) {
  final text = _errorText(error).toLowerCase();
  if (text.contains('timeout') || text.contains('timed out')) return 'timeout';
  if (text.contains('source error')) return 'source_error';
  if (text.contains('unexpected runtime error')) return 'unexpected';
  if (text.contains('remote error')) return 'remote';
  if (text.contains('invalid response code') || text.contains('response code')) return 'io_http';
  if (text.contains('socket') || text.contains('host lookup') || text.contains('connect')) {
    return 'io_network';
  }
  if (error is PlatformException) return 'platform';
  return 'other';
}

/// حدث الأثر المقابل لنوع الفشل.
String reconnectEventFor(PlaybackFailure failure) {
  switch (failure) {
    case PlaybackFailure.network:
      return 'RECONNECT_NETWORK_ERROR';
    case PlaybackFailure.httpError:
      return 'RECONNECT_HTTP_ERROR';
    case PlaybackFailure.urlExpired:
      return 'RECONNECT_URL_EXPIRED';
    case PlaybackFailure.unsupported:
      return 'RECONNECT_UNSUPPORTED';
    case PlaybackFailure.unknown:
      return 'RECONNECT_ERROR';
  }
}

/// إعادة اتصال واحدة في المرة، بملكية واضحة للمشغّل.
///
/// القواعد:
/// - [run] نداء واحد شغّال: أي نداء تاني بيرجّع نفس الـFuture بدل ما يبني
///   مشغّل خارجي.
/// - [invalidate] بيرفع الجيل؛ أي محاولة قديمة بعد كده بتتخلص من نسختها
///   وترجع من غير ما تلمس المشغّل النشط.
/// - المشغّل القديم بيتوقف قبل ما الجديد يتعمل، والجديد بياخد مكانه بس بعد
///   ما يثبت إنه جاهز، والقديم بيتخلص منه بعد كده.
class ReconnectRunner {
  ReconnectRunner({
    required this.factory,
    required this.current,
    required this.adopt,
    this.attempts = 15,
    this.delay = const Duration(seconds: 2),
    this.refreshUrl,
    this.factoryForUrl,
    this.maxRefreshes = 1,
    Future<void> Function(Duration duration)? sleep,
    bool Function()? isAlive,
  })  : _sleep = sleep ?? _defaultSleep,
        _isAlive = isAlive ?? (() => true);

  final PlaybackFactory factory;

  /// بيجيب رابط جديد لما الرابط القديم يبقى منتهي/مرفوض. الرابط الموقّع
  /// عمره قصير، وإعادة المحاولة على نفس الرابط الميت مش بتنفع.
  final Future<String?> Function()? refreshUrl;

  /// بيبني مشغّل على الرابط الجديد.
  final PlaybackFactory Function(String url)? factoryForUrl;

  /// أقصى عدد تحديثات للرابط في الجلسة: واحد. من غير السقف ده بنعمل حلقة
  /// استخراج لا نهائية.
  final int maxRefreshes;
  int _refreshes = 0;
  final PlaybackHandle? Function() current;
  final void Function(PlaybackHandle fresh) adopt;
  final int attempts;
  final Duration delay;
  final Future<void> Function(Duration duration) _sleep;
  final bool Function() _isAlive;

  Future<bool>? _inflight;
  int _generation = 0;

  static Future<void> _defaultSleep(Duration duration) => Future<void>.delayed(duration);

  bool get running => _inflight != null;
  int get generation => _generation;

  /// بيرفع الجيل: كل محاولة شغّالة بقت قديمة. بيتنادى وقت الخروج من
  /// الشاشة أو لما المصدر يتغيّر.
  void invalidate() {
    _generation++;
    _refreshes = 0;
  }

  bool _alive(int generation) => generation == _generation && _isAlive();

  /// محاولة إعادة اتصال واحدة. بترجّع true لو مشغّل جديد بقى هو النشط.
  Future<bool> run({PlaybackFailure? reason}) {
    final running = _inflight;
    if (running != null) return running;
    final future = _run(reason);
    _inflight = future;
    return future;
  }

  Future<bool> _run(PlaybackFailure? reason) async {
    final generation = _generation;
    final old = current();
    if (old == null) {
      _inflight = null;
      return false;
    }
    // رابط منتهي أو 403/410: بنجيب رابط جديد قبل أي إعادة محاولة، ومرة
    // واحدة بس في الجلسة.
    var build = factory;
    final stale = reason == PlaybackFailure.urlExpired || reason == PlaybackFailure.httpError;
    if (stale && refreshUrl != null && factoryForUrl != null && _refreshes < maxRefreshes) {
      _refreshes++;
      String? fresh;
      try {
        fresh = await refreshUrl!();
      } catch (_) {
        fresh = null;
      }
      if (fresh != null && fresh.isNotEmpty) {
        final url = fresh;
        build = factoryForUrl!(url);
        PlayTrace.instance.log('RECONNECT_REFRESHED_URL');
      } else {
        PlayTrace.instance.log('RECONNECT_REFRESH_FAILED');
      }
    }
    final position = old.position;
    final wasPlaying = old.isPlaying;
    final speed = old.speed;
    final volume = old.volume;
    try {
      // ١) وقف القديم: ممنوع مشغّلين شغّالين في نفس الوقت.
      try {
        await old.pause();
      } catch (_) {
        // مش مشكلة: لو مش قادر يوقف، المحاولة نفسها هتفشل.
      }
      for (var attempt = 1; attempt <= attempts; attempt++) {
        PlayTrace.instance.log(
          'RECONNECT_ATTEMPT',
          fields: <String, String>{'attempt': '$attempt', 'of': '$attempts'},
        );
        await _sleep(delay);
        if (!_alive(generation)) return false;
        PlaybackHandle? fresh;
        try {
          fresh = build();
          await fresh.initialize();
          await fresh.seekTo(position);
          try {
            await fresh.setSpeed(speed);
          } catch (_) {
            // السرعة مش حرجة: الفيديو يشتغل بأي سرعة.
          }
          try {
            await fresh.setVolume(volume);
          } catch (_) {}
          // ٥) التحقق قبل التبديل: الشاشة لسه موجودة والمحاولة لسه حالية.
          if (!_alive(generation)) {
            await _disposeQuietly(fresh);
            return false;
          }
          // ٧) نكمل بس لو كان شغّال قبل القطع.
          if (wasPlaying) await fresh.play();
          if (!_alive(generation)) {
            await _disposeQuietly(fresh);
            return false;
          }
          // ٦) نقل الملكية.
          adopt(fresh);
          PlayTrace.instance.log(
            'RECONNECT_SUCCESS',
            fields: <String, String>{'attempt': '$attempt', 'resumed': wasPlaying ? '1' : '0'},
          );
          // ٨) القديم بيتخلص منه بعد ما الجديد بقى هو النشط.
          await _disposeQuietly(old);
          return true;
        } catch (error) {
          // أي فشل في التهيئة/التمرير/التشغيل: النسخة الجديدة بتتخلص فورًا
          // ومابتتبناش على الشاشة.
          await _disposeQuietly(fresh);
          final failure = classifyPlaybackError(error);
          // kind=unknown لوحده ماكانش بيقول حاجة. بنكتب جنبه سبب مقروء:
          // نوع الاستثناء، كود ExoPlayer لو موجود، والحالة لو في الرسالة.
          PlayTrace.instance.log(
            reconnectEventFor(failure),
            fields: <String, String>{
              'attempt': '$attempt',
              'kind': failure.name,
              'reason': playbackErrorReason(error),
              'code': exoErrorCode(_errorText(error)) ?? '-',
              'http': '${httpStatusFrom(_errorText(error)) ?? '-'}',
              'detail': describePlayerError(error),
            },
          );
          // فشل دايم: إعادة المحاولة على نفس الرابط مش هتصلّحه.
          if (failure == PlaybackFailure.urlExpired || failure == PlaybackFailure.unsupported) {
            PlayTrace.instance.log(
              'RECONNECT_EXHAUSTED',
              fields: <String, String>{'attempts': '$attempt', 'reason': failure.name},
            );
            return false;
          }
        }
      }
      PlayTrace.instance.log('RECONNECT_EXHAUSTED', fields: <String, String>{'attempts': '$attempts'});
      return false;
    } finally {
      _inflight = null;
    }
  }

  Future<void> _disposeQuietly(PlaybackHandle? handle) async {
    if (handle == null) return;
    try {
      await handle.dispose();
    } catch (_) {
      // المشغّل اليتيم بيتشال من الذاكرة على أي حال.
    }
  }
}

/// صوت في الخلفية: الواجهة بتشغّل الخدمة الأمامية وبتحدّث الإشعار،
/// وأزرار الإشعار بترجع هنا كأحداث.
library;

import 'dart:async';

import 'package:flutter/services.dart';

import 'play_trace.dart';

class PlaybackServiceBridge {
  PlaybackServiceBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('safi/playback') {
    _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final StreamController<String> _actions = StreamController<String>.broadcast();

  /// الأوامر من الإشعار: toggle / next / prev / close / ended.
  Stream<String> get actions => _actions.stream;

  final StreamController<int> _positions = StreamController<int>.broadcast();

  /// مواضع المشغّل بتاع الخدمة بالمللي ثانية، كل نص ثانية وهو شغّال.
  Stream<int> get positions => _positions.stream;

  Future<void> _onCall(MethodCall call) async {
    if (call.method == 'action') {
      final action = call.arguments;
      if (action is String && action.isNotEmpty) _actions.add(action);
      return;
    }
    if (call.method == 'position') {
      final value = call.arguments;
      if (value is int) _positions.add(value);
    }
  }

  /// مشغّل الخدمة: بيفتح الرابط بنفسه ويشغّل من [position]. من هنا الصوت
  /// بيفضل شغّال والنشاط مقفول أو مقتول.
  /// بترجّع false لو الخدمة مش قادرة تشتغل (أندرويد ١٢+ بيرفض البدء من
  /// الخلفية): ساعتها الشاشة بترجّع الصوت للـengine بدل ما تسيبه واقف.
  Future<bool> prepare({
    required String url,
    required String title,
    Duration position = Duration.zero,
    double speed = 1,
    bool playing = true,
    bool secret = false,
  }) async {
    return _invoke('prepare', <String, Object>{
      'url': url,
      'title': title,
      'secret': secret,
      'positionMs': position.inMilliseconds,
      'speed': speed,
      'playing': playing,
    });
  }

  Future<void> playerPlay() => _invoke('playerPlay', const <String, Object>{});
  Future<void> playerPause() => _invoke('playerPause', const <String, Object>{});
  Future<void> playerSeek(Duration position) => _invoke('playerSeek', <String, Object>{
        'positionMs': position.inMilliseconds,
      });
  Future<void> playerSpeed(double speed) => _invoke('playerSpeed', <String, Object>{
        'speed': speed,
      });

  Future<void> start({
    required String title,
    required bool playing,
    bool secret = false,
  }) async {
    await _invoke('start', <String, Object>{
      'title': title,
      'playing': playing,
      'secret': secret,
    });
  }

  /// [playing] فاضي معناه «ماتغيّرش حالة التشغيل»: الخدمة هي اللي شغّالة
  /// بعد التسليم، والقيمة اللي جاية من الـengine وقتها كذبة (الـengine
  /// متوقف عمدًا)، ودفعها كان بيخلّي الخدمة تقفل وتفتح في نفس الثانية.
  Future<void> update({
    required String title,
    bool? playing,
    bool secret = false,
  }) async {
    await _invoke('update', <String, Object>{
      'title': title,
      if (playing != null) 'playing': playing,
      'secret': secret,
    });
  }

  Future<void> stop() => _invoke('stop', const <String, Object>{});

  /// الحالة الحقيقية من الخدمة: wakelock و playing و secret.
  Future<Map<String, String>> state() async {
    try {
      final raw = await _channel.invokeMapMethod<String, String>('state');
      return raw ?? const <String, String>{};
    } catch (_) {
      return const <String, String>{};
    }
  }

  Future<bool> _invoke(String method, Map<String, Object> args) async {
    try {
      final ok = await _channel.invokeMethod<bool>(method, args);
      // أندرويد ١٢+ بيرفض بدء خدمة أمامية من الخلفية
      // (ForegroundServiceStartNotAllowedException). النداء بيرجع false
      // بدل ما يختفي في catch، والسطر بيقول إن الخدمة ماشتغلتش.
      if (ok == false) {
        PlayTrace.instance.log(
          'BG_AUDIO_SERVICE',
          fields: <String, String>{
            'started': '0',
            'reason': 'start_refused',
            'call': method,
          },
        );
        return false;
      }
      return true;
    } catch (_) {
      // خدمة الخلفية مش أساسية للتشغيل: لو الجهاز رفضها، الفيديو بيكمّل
      // عادي في المقدمة.
      return false;
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_actions.close());
    unawaited(_positions.close());
  }
}

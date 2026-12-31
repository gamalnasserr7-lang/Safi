/// صوت في الخلفية: الواجهة بتشغّل الخدمة الأمامية وبتحدّث الإشعار،
/// وأزرار الإشعار بترجع هنا كأحداث.
library;

import 'dart:async';

import 'package:flutter/services.dart';

class PlaybackServiceBridge {
  PlaybackServiceBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('safi/playback') {
    _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final StreamController<String> _actions = StreamController<String>.broadcast();

  /// الأوامر من الإشعار: toggle / next / prev / close.
  Stream<String> get actions => _actions.stream;

  Future<void> _onCall(MethodCall call) async {
    if (call.method == 'action') {
      final action = call.arguments;
      if (action is String && action.isNotEmpty) _actions.add(action);
    }
  }

  Future<void> start({required String title, required bool playing}) async {
    await _invoke('start', <String, Object>{'title': title, 'playing': playing});
  }

  Future<void> update({required String title, required bool playing}) async {
    await _invoke('update', <String, Object>{'title': title, 'playing': playing});
  }

  Future<void> stop() => _invoke('stop', const <String, Object>{});

  Future<void> _invoke(String method, Map<String, Object> args) async {
    try {
      await _channel.invokeMethod<void>(method, args);
    } catch (_) {
      // خدمة الخلفية مش أساسية للتشغيل: لو الجهاز رفضها، الفيديو بيكمّل
      // عادي في المقدمة.
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_actions.close());
  }
}

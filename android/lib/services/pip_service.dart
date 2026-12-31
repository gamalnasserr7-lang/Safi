/// صورة في صورة: الواجهة بتتكلم مع الجانب الأصلي على قناة `safi/pip`.
///
/// القرارات (متى نوقف الصوت لما النافذة تتقفل) في `player_logic`، والخدمة
/// دي بتنقل الأوامر بس — عشان تتختبر من غير جهاز.
library;

import 'dart:async';

import 'package:flutter/services.dart';

class PipService {
  PipService({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('safi/pip') {
    _channel.setMethodCallHandler(_onCall);
  }

  final MethodChannel _channel;
  final StreamController<bool> _modes = StreamController<bool>.broadcast();

  /// دخل/طلع من نافذة PiP.
  Stream<bool> get modeChanges => _modes.stream;

  Future<void> _onCall(MethodCall call) async {
    if (call.method == 'pipMode') {
      _modes.add(call.arguments == true);
    } else if (call.method == 'pipToggle') {
      _toggles.add(null);
    }
  }

  final StreamController<void> _toggles = StreamController<void>.broadcast();

  /// المستخدم دوس زرار التشغيل جوه نافذة PiP.
  Stream<void> get toggles => _toggles.stream;

  /// الجهاز بيدعم PiP؟ (أندرويد ٨+ وفيه الميزة)
  Future<bool> supported() async {
    try {
      return await _channel.invokeMethod<bool>('supported') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// بيدخل PiP بنسبة صورة الفيديو. بيرجّع false لو النظام رفض.
  Future<bool> enter({
    required int width,
    required int height,
    required bool playing,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('enter', <String, Object>{
            'width': width,
            'height': height,
            'playing': playing,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// الزرار جوه النافذة بيتغير مع حالة التشغيل.
  Future<void> update({required bool playing}) async {
    try {
      await _channel.invokeMethod<void>('update', <String, Object>{
        'playing': playing,
      });
    } catch (_) {
      // مفيش PiP شغّال: مفيش حاجة نحدّثها.
    }
  }

  void dispose() {
    _channel.setMethodCallHandler(null);
    unawaited(_modes.close());
    unawaited(_toggles.close());
  }
}

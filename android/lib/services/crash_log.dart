import 'package:flutter/services.dart';

/// سجل آخر انهيار على الجهاز: ملف نصي في مجلد التطبيق، بيتقرا في صفحة
/// الأدمن وبيتنسخ منها. الغرض إن أي انهيار يجيب الـstack بدل التخمين.
class CrashLog {
  const CrashLog._();

  static const MethodChannel _channel = MethodChannel('safi/crash');

  static Future<String> read() async {
    try {
      return await _channel.invokeMethod<String>('read') ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> write(String source, String text) async {
    try {
      await _channel.invokeMethod<void>('write', <String, Object?>{
        'source': source,
        'text': text,
      });
    } catch (_) {
      // السجل مش أهم من التطبيق نفسه.
    }
  }

  static Future<void> clear() async {
    try {
      await _channel.invokeMethod<void>('clear');
    } catch (_) {
      // مفيش حاجة.
    }
  }
}

import 'package:flutter/services.dart';

/// الرابط الأول في نص جاي من «مشاركة» من تطبيق تاني.
///
/// يوتيوب وتيك توك بيبعتوا عنوان الفيديو وبعده الرابط، فالاستخراج هنا بيدوّر
/// على أول رابط http/https وبس.
String? firstUrlIn(String? text) {
  final raw = text?.trim();
  if (raw == null || raw.isEmpty) return null;
  final match = RegExp("https?://[^\\s\"'<>]+", caseSensitive: false).firstMatch(raw);
  if (match == null) return null;
  return match.group(0)?.replaceAll(RegExp(r'''[.,)\]}>"'،؛]+$'''), '');
}

/// قناة المشاركة مع أندرويد.
class ShareService {
  static const MethodChannel _channel = MethodChannel('safi/share');

  /// النص اللي فتح التطبيق، أو null لو التطبيق اتفتح عادي.
  Future<String?> initialText() async {
    try {
      return await _channel.invokeMethod<String>('initialText');
    } catch (_) {
      return null;
    }
  }

  /// مشاركة جديدة والتطبيق شغّال في الخلفية.
  void listen(void Function(String text) onShared) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'shared') {
        final text = call.arguments as String?;
        if (text != null && text.isNotEmpty) onShared(text);
      }
      return null;
    });
  }
}

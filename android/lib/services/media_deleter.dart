import 'package:flutter/services.dart';

/// حذف الملف من الجهاز فعلًا (مش إزالة من القائمة بس).
///
/// بيستخدم قناة أندرويد اللي بتشيل الملف من الميديا ستور ومن التخزين،
/// وبترجع نتيجة واضحة: اتحذف، مش موجود، الصلاحية مرفوضة، أو فشل.
class MediaDeleter {
  const MediaDeleter._();

  static const MethodChannel _channel = MethodChannel('safi/files');

  /// بترجع واحدة من: deleted / missing / denied / failed / unsupported.
  static Future<String> delete(String path) async {
    try {
      final result = await _channel.invokeMethod<String>('delete', {'path': path});
      return result ?? 'failed';
    } on MissingPluginException {
      return 'unsupported';
    } catch (_) {
      return 'failed';
    }
  }
}

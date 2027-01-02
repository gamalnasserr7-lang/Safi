import 'package:flutter/services.dart';

/// المسار اللي بييجي مع فتح التطبيق من إشعار التحديث.
///
/// أندرويد بيبعت `safi.route=update` مع الـintent، والواجهة بتترجمه لتاب
/// الإعدادات + لمحة على صف التحديث. المنطق هنا نقي (من غير قناة ولا شاشة)
/// عشان يتختبر لوحده.
class UpdateRoute {
  /// «افتح على صف التحديث».
  static const String update = 'update';

  /// ترتيب التابات في الشريط السفلي: ٠ تنزيل، ١ المكتبة، ٢ الإعدادات.
  static const int downloadsTab = 0;
  static const int settingsTab = 2;

  /// التاب اللي المفروض يتفتح للمسار ده، أو null لو المسار مش معروف.
  static int? tabFor(String? route) {
    switch (route?.trim()) {
      case update:
        return settingsTab;
      case 'downloads':
        return downloadsTab;
      default:
        return null;
    }
  }

  /// هل المسار ده معناه «روح لصف التحديث واعمل عليه لمحة»؟
  static bool focusesUpdate(String? route) => route?.trim() == update;
}

/// قناة المسار مع أندرويد (نفس فكرة قناة المشاركة).
class UpdateRouteChannel {
  static const MethodChannel _channel = MethodChannel('safi/route');

  /// المسار اللي فتح التطبيق، أو null لو التطبيق اتفتح عادي.
  Future<String?> initialRoute() async {
    try {
      return await _channel.invokeMethod<String>('initialRoute');
    } catch (_) {
      return null;
    }
  }

  /// مسار جديد والتطبيق شغّال في الخلفية (المستخدم دوس على الإشعار).
  void listen(void Function(String route) onRoute) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'route') {
        final route = call.arguments as String?;
        if (route != null && route.isNotEmpty) onRoute(route);
      }
      return null;
    });
  }
}

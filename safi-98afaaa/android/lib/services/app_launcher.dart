import 'package:url_launcher/url_launcher.dart';

/// يفتح رابط بره التطبيق: تطبيق الموقع لو موجود، وإلا المتصفح.
///
/// كل حاجة بتتم على الجهاز، ومفيش أي حاجة بتتبعت لأي سيرفر.
class AppLauncher {
  const AppLauncher._();

  static Future<bool> open(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    try {
      // externalApplication بيسيب أندرويد يختار تطبيق الموقع لو مسجّل للرابط،
      // وبيرجع للمتصفح لو مش موجود.
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return true;
    } catch (_) {
      // بنكمّل على المحاولة التانية.
    }
    try {
      return await launchUrl(uri);
    } catch (_) {
      return false;
    }
  }
}

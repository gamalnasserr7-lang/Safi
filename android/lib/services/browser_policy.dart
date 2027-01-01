/// قواعد المتصفح الداخلي: كل قرار بيتاخد هنا، من غير أي بلوجن، عشان
/// يتختبر لوحده ويتشرح في مكان واحد.
library;

import 'shield_filter.dart';

/// عنوان يوتيوب اللي المتصفح بيفتحه أول مرة.
const String youtubeBrowserHome = 'https://m.youtube.com/';

/// وصف المتصفح اللي بنقدّمه للصفحة.
///
/// الـWebView بيحط "wv" في وصفه، ويوتيوب بيعرض نسخة محدودة لما يشوفه.
/// الوصف ده هو نفس محرك الجهاز، بس معرّف كروم على أندرويد: الصفحة بتفتح
/// زي ما بتفتح في المتصفح.
const String browserUserAgent =
    'Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/126.0.0.0 Mobile Safari/537.36';

/// قرار واحد في أي تنقّل جوّه المتصفح.
enum BrowserNavDecision {
  /// بنكمّل للصفحة الجديدة.
  follow,

  /// بنرفض التنقّل في صمت، والصفحة بتفضل زي ما هي.
  ignore,
}

class BrowserPolicy {
  const BrowserPolicy._();

  /// الجملة الوحيدة اللي بتظهر لو الصفحة نفسها مفتحتش.
  static const String failureLine = 'الصفحة مفتحتش. تقدر تفتحها في المتصفح.';

  /// http و https بس.
  ///
  /// أي مخطط تاني (intent:// و market:// و tel: و mailto: و blob: و data:)
  /// بيحاول يفتح تطبيق تاني أو يعمل ملف، والاتنين مش مكان المتصفح ده:
  /// بيترفضوا في صمت من غير أي رسالة، والصفحة بتفضل مكانها.
  static BrowserNavDecision decide(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return BrowserNavDecision.ignore;
    if (uri.scheme != 'http' && uri.scheme != 'https') return BrowserNavDecision.ignore;
    if (isDownloadAttempt(uri)) return BrowserNavDecision.ignore;
    if (isBlockedYoutubeSurface(uri)) return BrowserNavDecision.ignore;
    // النطاقات المحجوبة كانت بتتفتح في المتصفح الداخلي: الفحص كان على
    // التنزيل بس. دلوقتي التنقّل نفسه بيترفض.
    //
    // والفحص الكامل بيترد على كل عنوان: onNavigationRequest بيتبعت لكل
    // طلب (بما فيه التحويل)، فالصفحة اللي بتحوّل لنطاق محجوب بتترفض في
    // نص الطريق، مش بس العنوان الأول. الفحص الكامل كمان بيمسك نطاق
    // مكتوب punycode وكلمة محجوبة في المسار.
    if (isBlockedHost(uri.host)) return BrowserNavDecision.ignore;
    if (shieldCheck(url).blocked) return BrowserNavDecision.ignore;
    return BrowserNavDecision.follow;
  }

  /// يوتيوب بيحاول يبدأ تنزيل من روابط الميديا الخام.
  ///
  /// المتصفح مابينزّلش حاجة بنفسه، فلو سبنا الطلب بيفضل معلّق والصفحة
  /// مستنية تنزيل مش هيحصل. بنرفضه في صمت: الصفحة مابتتغيّرش والصف
  /// مابيقعش.
  static bool isDownloadAttempt(Uri uri) {
    final host = uri.host.toLowerCase();
    if (host == 'googlevideo.com' || host.endsWith('.googlevideo.com')) return true;
    final path = uri.path.toLowerCase();
    if (path.contains('videoplayback')) return true;
    return _downloadExtensions.any(path.endsWith);
  }

  static const _downloadExtensions = <String>['.mp4', '.m4a', '.webm', '.apk', '.zip'];

  /// الخطأ ده معناه إن الصفحة نفسها مفتحتش؟
  ///
  /// مورد فرعي فشل (صورة أو إعلان) مش معناه إن الصفحة واقعة، والطلب
  /// الملغي (-999، بيحصل مع كل تنقّل جديد) مش خطأ أصلًا.
  static bool isFatalLoadError({required int errorCode, required bool? isForMainFrame}) {
    if (isForMainFrame == false) return false;
    if (errorCode == -999) return false;
    return true;
  }
}

/// مسارات يوتيوب الممنوعة: الرئيسية والريلز والإعدادات والحساب.
const List<String> blockedYoutubePrefixes = <String>[
  '/feed',
  '/shorts',
  '/account',
  '/settings',
  '/premium',
  '/trending',
  '/gaming',
  '/upload',
  '/paid_memberships',
];

/// مسارات يوتيوب المسموحة: البحث، الفيديو، قوايم التشغيل، والقنوات.
const List<String> allowedYoutubePrefixes = <String>[
  '/results',
  '/watch',
  '/playlist',
  '/@',
  '/channel/',
  '/c/',
  '/user/',
  '/hashtag/',
];

bool isYoutubeHost(String host) {
  final value = host.toLowerCase();
  return value == 'youtube.com' ||
      value.endsWith('.youtube.com') ||
      value == 'youtu.be' ||
      value.endsWith('.youtu.be');
}

/// الرابط ده بتاع يوتيوب؟ بيقبل الشكل الكامل والقصير (`youtu.be`) ومن غير
/// `https://`، لأن اللي بيتكتب في الشريط أو بيتلصق مش دايمًا كامل.
bool isYoutubeUrl(String raw) {
  final value = raw.trim();
  if (value.isEmpty) return false;
  final uri = Uri.tryParse(value.contains('://') ? value : 'https://$value');
  if (uri == null || uri.host.isEmpty) return false;
  return isYoutubeHost(uri.host);
}

/// وجهة الضغط على شريحة موقع.
///
/// يوتيوب مالوش صفحة جوّه صافي: البحث والنتايج من المحرك وواجهتنا، فشريحته
/// بتودّي على البحث بتاعنا مش على المتصفح الداخلي. الباقي بيفتح في المتصفح.
enum SiteRoute { safiSearch, browser }

SiteRoute siteRouteFor(String url) =>
    isYoutubeUrl(url) ? SiteRoute.safiSearch : SiteRoute.browser;

/// الصفحة دي سطح يوتيوب ممنوع (الرئيسية، الريلز، الإعدادات...)؟
///
/// القرار على شكل العنوان مش على شكل الصفحة: مش بيتأثر بتغيير يوتيوب
/// لشكل صفحاتها، وبيعتمد على مسارات معروفة.
bool isBlockedYoutubeSurface(Uri uri) {
  if (!isYoutubeHost(uri.host)) return false;
  // روابط youtu.be المختصرة دايمًا فيديو واحد.
  final host = uri.host.toLowerCase();
  if (host == 'youtu.be' || host.endsWith('.youtu.be')) return false;
  final path = uri.path.toLowerCase();
  if (path.isEmpty || path == '/') return true;
  for (final prefix in blockedYoutubePrefixes) {
    if (path == prefix || path.startsWith('$prefix/')) return true;
  }
  for (final prefix in allowedYoutubePrefixes) {
    if (path.startsWith(prefix)) return false;
  }
  // أي مسار يوتيوب تاني مش في القايمة المسموحة بيتقفل.
  return true;
}

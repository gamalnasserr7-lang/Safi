import 'ytdlp_service.dart';

/// إصدار التطبيق اللي بيتحط في تقرير الخطأ. بيتغيّر مع `pubspec.yaml`.
const String safiAppVersion = '1.0.0';

/// الحالات اللي بيشوفها المستخدم على كارت فاشل.
///
/// [neutral] معناها إن مفيش جملة حقيقية تتقال: الصف بيفضل ساكت، والسبب
/// الحقيقي بيتحفظ في صفحة الأدمن بس.
enum FriendlyState { noNetwork, noSpace, videoUnavailable, neutral }

extension FriendlyStateLabel on FriendlyState {
  String? get label => switch (this) {
    FriendlyState.noNetwork => 'مفيش نت',
    FriendlyState.noSpace => 'مفيش مساحة',
    FriendlyState.videoUnavailable => 'الفيديو مش متاح',
    FriendlyState.neutral => null,
  };
}

/// بيحوّل رسالة المحرك الإنجليزية لرسالة عربية قصيرة مع خطوة عملية.
///
/// الترتيب مهم: أول قاعدة بتطابق هي اللي بتفوز، فالحالات الخاصة قبل العامة.
class ErrorMapper {
  const ErrorMapper._();

  /// نصوص الأخطاء اللي معناها «مفيش نت».
  static const List<String> networkNeedles = [
    'enotfound',
    'failed to resolve',
    'getaddrinfo',
    'network is unreachable',
    'connection refused',
    'timed out',
    'timeout',
    'temporary failure',
    'socketexception',
    'connection reset',
    'name or service not known',
    'urlopen error',
    'errno -2',
    'errno -3',
    'no address associated',
    'ssl',
    'handshake',
  ];

  /// نصوص الأخطاء اللي معناها «مفيش مساحة».
  static const List<String> spaceNeedles = [
    'no space left',
    'enospc',
    'disk full',
    'not enough space',
    'insufficient storage',
    'المساحة مش كفاية',
    'مفيش مساحة',
  ];

  /// نصوص الأخطاء اللي معناها إن الفيديو نفسه مش متاح.
  static const List<String> unavailableNeedles = [
    'private video',
    'video unavailable',
    'this video is unavailable',
    'has been removed',
    'no longer available',
    'terminated',
    'members-only',
    'members only',
    'age-restricted',
    'age restricted',
    'sign in to view',
    'removed by the uploader',
    'not available in your country',
    'available in your country',
    'blocked it in your country',
    'geo restricted',
    'geo-restricted',
    'in your country',
  ];

  /// الحالات اللي بتوصل للمستخدم على الكارت. تلاتة بس، وكلها جمل حقيقية عن
  /// الواقع: مفيش نت، مفيش مساحة، أو الفيديو نفسه مش متاح.
  static FriendlyState friendlyState(String? raw) {
    final lower = (raw ?? '').toLowerCase();
    if (networkNeedles.any(lower.contains)) return FriendlyState.noNetwork;
    if (spaceNeedles.any(lower.contains)) return FriendlyState.noSpace;
    if (unavailableNeedles.any(lower.contains)) {
      return FriendlyState.videoUnavailable;
    }
    // مفيش حالة حقيقية نعرفها: الكارت بيفضل محايد من غير أي كلام ضعيف،
    // والسبب الخام بيروح لصفحة الأدمن.
    return FriendlyState.neutral;
  }

  /// الجملة اللي بتتعرض، أو null لو الحالة محايدة (مفيش كلام على الكارت).
  static String? friendlyTitle(String? raw) => friendlyState(raw).label;

  /// جملة الفشل اللي على الكارت: السبب الحقيقي لو عرفناه، وإلا جملة عامة
  /// صادقة. الكارت مابيسكتش على فشل أبدًا — السكوت هو اللي خلّى صفوف
  /// «فشل» تبان واقفة من غير سبب.
  static const String genericFailure =
      'مش قادر أنزّل الفيديو ده دلوقتي. جرّب تاني بعد شوية.';

  static String cardSentence(String? raw) =>
      friendlyTitle(raw) ?? genericFailure;
}

/// جملة عربية واحدة لسبب فشل فتح ملف أو مجلد.
///
/// قبل كده كل فشل كان بيقول «مش لاقي تطبيق» حتى لو الملف نفسه اتمسح أو
/// المسار مش مقروء — والزرار كان بيبان ميت من غير سبب.
String openFailureMessage(OpenResult result, {bool folder = false}) {
  switch (result.error) {
    case 'missing_file':
      return 'الملف مش موجود على الجهاز، يمكن اتمسح.';
    case 'not_a_file':
      return 'المسار ده مش ملف.';
    case 'empty_path':
      return 'مسار الملف مش معروف.';
    case 'no_app':
      return folder
          ? 'مفيش تطبيق على الجهاز بيفتح المجلد.'
          : 'مفيش تطبيق على الجهاز بيفتح النوع ده.';
    case 'no_uri':
      return folder ? 'مش لاقي المجلد على الجهاز.' : 'مش لاقي الملف على الجهاز، يمكن اتمسح.';
    case 'no_folder_app':
      return 'مفيش تطبيق ملفات على الجهاز يفتح المجلد.';
    case 'no_plugin':
      return 'فتح الملفات مش متاح في النسخة دي.';
    default:
      return folder
          ? 'مش لاقي تطبيق على الجهاز يفتح المجلد.'
          : 'مش لاقي تطبيق يفتح الملف ده.';
  }
}

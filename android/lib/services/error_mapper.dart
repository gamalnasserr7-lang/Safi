import 'package:flutter/services.dart';

import 'ytdlp_service.dart';

/// إصدار التطبيق اللي بيتحط في تقرير الخطأ. بيتغيّر مع `pubspec.yaml`.
const String safiAppVersion = '0.1.0';

/// خطأ واحد بعد ما اترجم للعربي.
class ErrorInfo {
  const ErrorInfo({
    required this.title,
    required this.message,
    required this.raw,
    this.action,
  });

  /// عنوان قصير: «مفيش نت»، «الفيديو مش متاح»...
  final String title;

  /// جملة واحدة بتشرح اللي حصل.
  final String message;

  /// خطوة عملية واحدة يعملها المستخدم.
  final String? action;

  /// نص الخطأ الإنجليزي زي ما جه من المحرك.
  final String raw;
}

/// بيحوّل رسالة المحرك الإنجليزية لرسالة عربية قصيرة مع خطوة عملية.
///
/// الترتيب مهم: أول قاعدة بتطابق هي اللي بتفوز، فالحالات الخاصة قبل العامة.
class ErrorMapper {
  const ErrorMapper._();

  static ErrorInfo describe(String? raw) {
    final text = (raw ?? '').trim();
    final lower = text.toLowerCase();
    bool has(List<String> needles) => needles.any((needle) => lower.contains(needle));

    if (has(['access_network_state', 'securityexception', 'neither user', 'permission denial'])) {
      return ErrorInfo(
        title: 'صلاحية ناقصة في النظام',
        message: 'أندرويد رفض استعلام الشبكة اللي التطبيق بيعمله قبل التنزيل.',
        action: 'حدّث التطبيق لآخر نسخة، ولو المشكلة فضلت ابعت تقرير الخطأ.',
        raw: text,
      );
    }
    if (has(['wi-fi فقط', 'wifi فقط', 'no_network'])) {
      return ErrorInfo(
        title: 'مفيش نت مناسب',
        message: 'إعداد «تنزيل على Wi-Fi فقط» شغّال، أو مفيش شبكة متوصّلة.',
        action: 'وصّل الجهاز بـWi-Fi، أو اقفل الإعداد من الإعدادات.',
        raw: text,
      );
    }
    if (has([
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
    ])) {
      return ErrorInfo(
        title: 'مفيش نت',
        message: 'الجهاز مش قادر يوصل للموقع.',
        action: 'اتأكد من النت وجرّب تاني.',
        raw: text,
      );
    }
    if (has(['403', 'forbidden', 'access denied'])) {
      return ErrorInfo(
        title: 'الموقع رفض الطلب',
        message: 'الموقع رفض التحميل من غير تسجيل دخول أو من الشبكة دي.',
        action: 'جرّب تاني بعد شوية، أو جرّب رابط تاني من نفس الموقع.',
        raw: text,
      );
    }
    if (has([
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
    ])) {
      return ErrorInfo(
        title: 'الفيديو مش متاح',
        message: 'الفيديو خاص أو اتمسح أو محتاج تسجيل دخول.',
        action: 'جرّب رابط تاني.',
        raw: text,
      );
    }
    if (has([
      'available in your country',
      'not available in your country',
      'blocked it in your country',
      'geo restricted',
      'geo-restricted',
      'region',
    ])) {
      return ErrorInfo(
        title: 'محتوى محجوب في بلدك',
        message: 'الموقع بيحجب الفيديو ده في مصر.',
        action: 'جرّب رابط تاني متاح عندك.',
        raw: text,
      );
    }
    // المساحة قبل أي حاجة: فشل الدمج بسبب مساحة ناقصة بييجي من ffmpeg
    // وبيكون فيه كلمة postprocessing، فلو اتفحص بعد الـffmpeg هيتقال
    // للمستخدم إن المشكلة في ffmpeg وهي مش كده.
    if (has([
      'no space left',
      'enospc',
      'disk full',
      'not enough space',
      'insufficient storage',
      'المساحة مش كفاية',
    ])) {
      return ErrorInfo(
        title: 'المساحة خلصت',
        message: 'الجهاز مافيهوش مساحة كفاية للتنزيل والدمج.',
        action: 'فضّي مساحة، وبعدها جرّب تاني. الدمج محتاج ضعف حجم الفيديو مؤقتًا.',
        raw: text,
      );
    }
    if (has([
      'ffmpeg',
      'ffprobe',
      'postprocessing',
      'post-processing',
      'merger',
      'conversion failed',
      'could not write header',
      'codec not currently supported',
    ])) {
      return ErrorInfo(
        title: 'مشكلة في الدمج',
        message: 'التنزيل خلص، بس دمج الصوت مع الصورة فشل.',
        action: 'التطبيق بيحاول لوحده ينزّل نسخة واحدة جاهزة؛ لو لسه بيحصل، نزّل 720p.',
        raw: text,
      );
    }
    if (has(['permission denied', 'eacces', 'read-only file system'])) {
      return ErrorInfo(
        title: 'مش قادر أكتب الملف',
        message: 'أندرويد رفض الكتابة في مكان الحفظ.',
        action: 'جرّب تاني، ولو كرر، غيّر مجلد الحفظ من الإعدادات.',
        raw: text,
      );
    }
    if (has([
      'sign in to confirm',
      'not a bot',
      'confirm you',
      'cookies',
      'http error 429',
      'too many requests',
      'rate limit',
    ])) {
      return ErrorInfo(
        title: 'يوتيوب طلب تأكيد',
        message: 'الموقع شايف إن الطلبات كتير أو مش عادية وطلب تأكيد.',
        action: 'حدّث المحرك من الإعدادات، واستنى شوية قبل ما تجرّب تاني.',
        raw: text,
      );
    }
    return ErrorInfo(
      title: 'التنزيل وقف',
      message: text.isEmpty ? 'المحرك وقف من غير رسالة.' : 'حصل خطأ والمحرك وقف قبل ما الملف يكتمل.',
      action: 'جرّب تاني، ولو كرر ابعت تقرير الخطأ.',
      raw: text,
    );
  }

  /// نص التقرير اللي بيتنسخ: إصدار التطبيق والجهاز والخطأ وبس.
  ///
  /// الروابط بتتشال من النص عن قصد، عشان التقرير مايوصفش اللي المستخدم
  /// بيتفرج عليه، ولا يحمل أي حاجة شخصية.
  static String report({
    required ErrorInfo info,
    required String appVersion,
    required String device,
  }) {
    final cleaned = info.raw
        .replaceAll(RegExp(r'https?://\S+'), '[رابط]')
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    return [
      'صافي $appVersion',
      device,
      '---',
      info.title,
      if (cleaned.isNotEmpty) cleaned else '(مفيش تفاصيل من المحرك)',
    ].join('\n');
  }
}

/// نسخ تقرير الخطأ للحافظة، مع تخزين اسم الجهاز مرة واحدة.
class ErrorReport {
  const ErrorReport._();

  static String? _device;

  static Future<void> copy(ErrorInfo info) async {
    final device = _device ??= await YtdlpService().deviceLabel();
    final text = ErrorMapper.report(
      info: info,
      appVersion: safiAppVersion,
      device: device,
    );
    await Clipboard.setData(ClipboardData(text: text));
  }
}

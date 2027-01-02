import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';

import 'ytdlp_service.dart';

/// نسخة جديدة موجودة على GitHub.
class UpdateInfo {
  const UpdateInfo({
    required this.versionCode,
    required this.sizeBytes,
    required this.downloadUrl,
  });

  final int versionCode;
  final int sizeBytes;
  final String downloadUrl;
}

enum UpdateCheckStatus { idle, checking, upToDate, available, failed }

/// كارت التحديث بيظهر إمتى؟
///
/// مرة واحدة في كل فتحة (يعني `alreadyShown` بتترجع false مع كل تشغيل)، وبس
/// لما فيه نسخة أحدث فعلًا. لو التطبيق محدّث مابيظهرش خالص، ومابيتكررش في
/// نفس الفتحة.
bool shouldShowUpdatePrompt({required UpdateCheckStatus status, required bool alreadyShown}) =>
    status == UpdateCheckStatus.available && !alreadyShown;

class UpdateResult {
  const UpdateResult(this.status, {this.info, this.error});

  final UpdateCheckStatus status;
  final UpdateInfo? info;
  final String? error;
}

/// فحص التحديث من صفحة الإصدارات العامة على GitHub.
///
/// المقارنة برقم الإصدار (`versionCode`) اللي بيتزوّد مع كل بناء في CI، مش
/// بالتاريخ ولا بالاسم. ولو الرقم مش موجود في صفحة الإصدارات، الفحص بيقول
/// إنه فشل بدل ما يدّعي إن التطبيق محدّث.
class UpdateService {
  static const String releasesUrl =
      'https://api.github.com/repos/gamalnasserr7-lang/Safi/releases/latest';

  static final RegExp _versionCodePattern = RegExp(r'versionCode:\s*(\d+)');

  /// رقم البناء من رقم الإصدار الكامل.
  ///
  /// APK اللي بيطلع من CI بياخد رقم تشغيل البناء + إزاحة المعمارية اللي
  /// Flutter بيضيفها (١٠٠٠ × ترتيب الـABI)، والريبو بينشر رقم البناء لوحده
  /// في صفحة الإصدارات. من غير ما نشيل الإزاحة، التطبيق بيفضل شايف نفسه
  /// أحدث من النشر وبيقول «محدث» وهو مش محدّث.
  static int buildNumberOf(int versionCode) {
    if (versionCode <= 0) return 0;
    final build = versionCode % 1000;
    return build == 0 ? versionCode : build;
  }

  /// قراءة رد GitHub. دالة نقية عشان تتختبر من غير شبكة.
  static UpdateInfo? parseRelease(String raw, {required int currentVersionCode}) {
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } catch (_) {
      return null;
    }
    if (decoded is! Map) return null;

    final body = decoded['body'];
    final match = body is String ? _versionCodePattern.firstMatch(body) : null;
    final versionCode = match == null ? null : int.tryParse(match.group(1)!);
    if (versionCode == null) return null;

    final assets = decoded['assets'];
    if (assets is! List) return null;
    Map? apk;
    for (final asset in assets) {
      if (asset is Map && (asset['name'] is String) && (asset['name'] as String).endsWith('.apk')) {
        apk = asset;
        break;
      }
    }
    if (apk == null) return null;

    final url = apk['browser_download_url'];
    if (url is! String || url.isEmpty) return null;
    final size = apk['size'];
    return UpdateInfo(
      versionCode: versionCode,
      sizeBytes: size is num ? size.toInt() : 0,
      downloadUrl: url,
    );
  }

  Future<UpdateResult> check() async {
    final service = YtdlpService();
    final current = await service.appVersionCode();
    try {
      final raw = await _get(releasesUrl);
      final info = parseRelease(raw, currentVersionCode: current);
      if (info == null) {
        return const UpdateResult(
          UpdateCheckStatus.failed,
          error: 'صفحة الإصدارات مفيهاش رقم إصدار، فمش قادر أقارن. هتأكد بنفسك من صفحة التحميل.',
        );
      }
      // المقارنة برقم البناء، لأن رقم الـAPK نفسه فيه إزاحة المعمارية.
      final currentBuild = buildNumberOf(current);
      final newer = info.versionCode > current || info.versionCode > currentBuild;
      return UpdateResult(
        newer ? UpdateCheckStatus.available : UpdateCheckStatus.upToDate,
        info: info,
      );
    } catch (_) {
      return const UpdateResult(
        UpdateCheckStatus.failed,
        error: 'تعذّر التحقق من التحديث. اتأكد من النت.',
      );
    }
  }

  Future<String> _get(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 15);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set(HttpHeaders.acceptHeader, 'application/vnd.github+json');
      request.headers.set(HttpHeaders.userAgentHeader, 'Safi-Android');
      final response = await request.close().timeout(const Duration(seconds: 20));
      if (response.statusCode != 200) {
        throw HttpException('HTTP ${response.statusCode}');
      }
      return await response.transform(utf8.decoder).join();
    } finally {
      client.close(force: true);
    }
  }
}

/// مرحلة تثبيت التحديث زي ما المستخدم شايفها في الصف.
///
/// [permission] معناها إن النسخة نزلت واتأكدنا منها، والناقص بس إذن
/// «تثبيت تطبيقات غير معروفة». الملف بيفضل مكانه، والرجوع من شاشة السماح
/// بيكمّل التثبيت من غير تنزيل تاني.
enum UpdateInstallStage { idle, downloading, permission, ready, failed }

/// تقدّم تنزيل نسخة التحديث زي ما الخدمة الأمامية بتقوله.
class ApkUpdateState {
  const ApkUpdateState({
    required this.phase,
    required this.downloaded,
    required this.total,
    this.error,
  });

  /// idle · downloading · installing · permission · done · failed
  final String phase;
  final int downloaded;
  final int total;
  final String? error;

  /// نسبة من ٠ لـ١، أو null لو الحجم الكلي مش معروف لسه.
  double? get fraction => total > 0 ? (downloaded / total).clamp(0.0, 1.0) : null;

  bool get running => phase == 'downloading';

  bool get finished =>
      phase == 'installing' || phase == 'permission' || phase == 'done' || phase == 'failed';
}

/// تنزيل نسخة التحديث عن طريق خدمة أندرويد الأمامية.
///
/// التنزيل مش في Dart: الخدمة بتنزّل في الخلفية بإشعار تقدّم، والواجهة بتسأل
/// عن الحالة كل نص ثانية وتعرض النسبة. كده التنزيل بيكمّل لو المستخدم خرج من
/// التطبيق أو قفل الشاشة.
class ApkUpdateDownloader {
  static const MethodChannel _channel = MethodChannel('safi/update');

  /// [expectedBytes] هو حجم الـasset من صفحة الإصدارات، والخدمة بتستخدمه
  /// تتأكد إن الملف نزل كامل قبل ما تعرض التثبيت.
  Future<bool> start(String url, {int expectedBytes = 0}) async {
    try {
      return await _channel.invokeMethod<bool>('start', {
        'url': url,
        'size': expectedBytes,
      }) ??
          false;
    } on PlatformException {
      return false;
    } on MissingPluginException {
      return false;
    }
  }

  Future<ApkUpdateState?> state() async {
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>('state');
      if (raw == null) return null;
      return ApkUpdateState(
        phase: (raw['phase'] as String?) ?? 'idle',
        downloaded: (raw['downloaded'] as num?)?.toInt() ?? 0,
        total: (raw['total'] as num?)?.toInt() ?? 0,
        error: raw['error'] as String?,
      );
    } on PlatformException {
      return null;
    } on MissingPluginException {
      return null;
    }
  }

  /// بيثبّت النسخة اللي نزلت خلاص، من غير أي تنزيل جديد.
  ///
  /// بيرجّع: installing · permission · failed · missing.
  Future<String?> installCached() async {
    try {
      return await _channel.invokeMethod<String>('installCached');
    } on PlatformException {
      return 'failed';
    } on MissingPluginException {
      return 'failed';
    }
  }

  Future<void> cancel() async {
    try {
      await _channel.invokeMethod<bool>('cancel');
    } on PlatformException {
      // مفيش تنزيل شغّال أصلًا.
    } on MissingPluginException {
      // مش أندرويد.
    }
  }
}

/// إشعارات التحديث والفحص الدوري في الخلفية.
///
/// كلها على نفس قناة `safi/update`: الصلاحية، وجدولة الفحص، وتثبيت نسخة
/// نزلت بالفعل. القناة واحدة لأن الحاجات دي بتخص مسار التحديث وبس.
class UpdateNotifier {
  static const MethodChannel _channel = MethodChannel('safi/update');

  /// هل المستخدم سامح بالإشعارات دلوقتي؟
  Future<bool> canNotify() async {
    try {
      return await _channel.invokeMethod<bool>('canNotify') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// بيطلب صلاحية الإشعارات (أندرويد ١٣+). على الأقدم بيرجّع true على طول.
  Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('notifications') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// جدولة الفحص الدوري في الخلفية (JobScheduler كل ٦ ساعات).
  Future<void> scheduleBackgroundCheck() async {
    try {
      await _channel.invokeMethod<bool>('scheduleCheck');
    } catch (_) {
      // مش أندرويد، أو الجدولة مش متاحة: الفحص في الواجهة بيفضل شغّال.
    }
  }
}

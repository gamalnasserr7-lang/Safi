import 'dart:convert';
import 'dart:io';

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
      return UpdateResult(
        info.versionCode > current ? UpdateCheckStatus.available : UpdateCheckStatus.upToDate,
        info: info,
      );
    } catch (_) {
      return const UpdateResult(
        UpdateCheckStatus.failed,
        error: 'تعذّر التحقق من التحديث. اتأكد من النت وجرّب تاني.',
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

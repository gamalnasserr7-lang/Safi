import 'dart:async';

import 'package:flutter/services.dart';

/// تشخيص رابط الميديا اللي المشغّل فشل فيه.
///
/// ليه ده موجود: لما ExoPlayer بيفشل، الرسالة اللي بتوصلنا من
/// `video_player` هي نص واحد زي
/// `Video player had error androidx.media3.exoplayer.ExoPlaybackException: Source error`.
/// ده نص `PlaybackException.getMessage()` وبس: كود الخطأ (`getErrorCode()`)
/// واسمه (`getErrorCodeName()`) والحالة اللي جوّه الـcause مش موجودين فيه،
/// فالتقرير كان بيقول «فشل» من غير ما يقول ليه.
///
/// الحل هنا: بنسأل الرابط نفسه سؤال واحد صغير (طلب واحد بمدى بايتين) من
/// جانب أندرويد، فبنعرف الحالة اللي رجعت فعلًا: 403 ولا 404 ولا 200، ونوع
/// المحتوى (فيديو ولا صفحة خطأ)، والمضيف، وهل الرابط فيه توقيع أو مدى.
/// الرابط نفسه مابيتسجلش في الأثر: المضيف والعَلامات بس.
class UrlFacts {
  const UrlFacts({required this.host, required this.signed, required this.ranged});

  final String host;

  /// الرابط فيه توقيع؟ (expire / sig / signature / sparams / pot)
  final bool signed;

  /// الرابط فيه مدى؟ (range / dur / clen)
  final bool ranged;

  static UrlFacts of(String url) {
    final uri = Uri.tryParse(url.trim());
    if (uri == null) return const UrlFacts(host: '-', signed: false, ranged: false);
    final query = <String>{};
    uri.queryParametersAll.forEach((key, _) => query.add(key.toLowerCase()));
    final path = uri.path.toLowerCase();
    return UrlFacts(
      host: uri.host.isEmpty ? '-' : uri.host,
      signed: query.contains('expire') ||
          query.contains('sig') ||
          query.contains('signature') ||
          query.contains('sparams') ||
          query.contains('pot') ||
          path.contains('/pot/'),
      ranged: query.contains('range') || query.contains('dur') || query.contains('clen'),
    );
  }
}

/// نتيجة التشخيص: اللي الرابط رد بيه، من غير الرابط نفسه.
class StreamProbeResult {
  const StreamProbeResult({
    required this.status,
    required this.type,
    required this.bytes,
    required this.read,
    required this.ms,
    required this.host,
    required this.signed,
    required this.ranged,
    this.error = '',
    this.head = '',
  });

  final int status;
  final String type;
  final int bytes;
  final int read;
  final int ms;

  /// معدل القراءة بالبايت في الثانية. صفر لو مفيش قياس.
  int get bytesPerSecond => ms <= 0 ? 0 : (read * 1000 / ms).round();
  final String host;
  final bool signed;
  final bool ranged;
  final String error;

  /// أول ٦٤ بايت من الجسم: بيهم بنعرف مانيفست HLS من ميديا.
  final String head;

  /// مانيفست HLS؟ (ملف صغير، مش ميديا).
  bool get isHlsManifest => head.trimLeft().startsWith('#EXTM3U');

  /// مانيفست DASH؟
  bool get isDashManifest =>
      head.contains('<MPD') || head.trimLeft().startsWith('<?xml');

  /// حقول الأثر: أسماء قصيرة، من غير أي رابط.
  Map<String, String> fields() => <String, String>{
        'probe': status == 0 ? 'no_response' : '$status',
        'type': type.isEmpty ? '-' : type,
        'bytes': '$bytes',
        'read': '$read',
        'probeMs': '$ms',
        'host': host,
        'sig': signed ? '1' : '0',
        'range': ranged ? '1' : '0',
        if (error.isNotEmpty) 'probeError': error,
      };
}

/// كود خطأ ExoPlayer واسمه، لو الرسالة فيها. الرسالة اللي وصلت في
/// الإصدار الحالي مابتجيبهمش، فالدالة دي بترجع null في الحالة العادية —
/// وده في نفسه معلومة بنكتبها في الأثر (`code=-`).
String? exoErrorCode(String? message) {
  if (message == null || message.isEmpty) return null;
  final name = RegExp(r'ERROR_CODE_[A-Z_]+').firstMatch(message);
  final number = RegExp(r'errorCode=(\d+)').firstMatch(message) ??
      RegExp(r'\((\d{1,4})\)\s*$').firstMatch(message);
  if (name == null && number == null) return null;
  final n = name?.group(0) ?? 'ERROR_CODE_UNKNOWN';
  return number == null ? n : '$n(${number.group(1)})';
}

/// كود HTTP من رسالة خطأ، لو موجود (Response code: 403، HTTP 410، ...).
int? httpStatusFrom(String? message) {
  if (message == null || message.isEmpty) return null;
  final match = RegExp(r'(?:response code|http|status)[^0-9]{0,12}([1-5][0-9]{2})',
          caseSensitive: false)
      .firstMatch(message);
  if (match == null) return null;
  return int.tryParse(match.group(1)!);
}

/// وصف قصير لخطأ المشغّل: النوع والرسالة، بدون أي رابط.
///
/// الرسالة بتتشال منها الروابط كلها (أي `https://...`) قبل التسجيل، وبتتقص
/// عند 160 حرف. الغرض إن التقرير يقول السبب، مش إنه يطلع رابط موقّع.
String describePlayerError(Object error) {
  final parts = <String>[];
  if (error is PlatformException) {
    parts.add('${error.code}: ${error.message ?? ''}');
  } else {
    parts.add('${error.runtimeType}: $error');
  }
  return redactText(parts.join(' '));
}

/// شيل الروابط من أي نص واقصمه: التقرير بيقول السبب، مش رابط موقّع.
String redactText(String text, {int limit = 160}) {
  var clean = text.replaceAll(RegExp(r'https?://[^\s"\\]+'), '<url>');
  clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
  return clean.length <= limit ? clean : '${clean.substring(0, limit)}…';
}

/// نداء التشخيص على جانب أندرويد (`safi/ytdlp` → `probeStream`).
///
/// الفشل هنا مش مشكلة: بترجع null، واللي بينادي بيكمّل من غيرها. المهلة
/// قصيرة عشان التشخيص مايبقاش هو السبب في انتظار المستخدم.
class StreamProbe {
  StreamProbe({MethodChannel? channel, this.timeout = const Duration(seconds: 6)})
      : _channel = channel ?? const MethodChannel('safi/ytdlp');

  final MethodChannel _channel;
  final Duration timeout;

  /// [bytes] قد إيه نقرأ فعلًا. الافتراضي بايتين (تشخيص سريع)؛ مسار
  /// التشغيل بيطلب ميجا كاملة عشان يقيس سرعة حقيقية، لأن 206 على
  /// بايتين مش دليل إن الستريم بيتحرك.
  Future<StreamProbeResult?> run(String url, {int bytes = 2}) async {
    final facts = UrlFacts.of(url);
    if (url.trim().isEmpty) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, Object?>(
        'probeStream',
        <String, Object?>{'url': url, 'bytes': bytes},
      ).timeout(timeout);
      if (raw == null) return null;
      int asInt(Object? value) => value is int ? value : int.tryParse('$value') ?? 0;
      final type = (raw['type'] ?? '').toString();
      return StreamProbeResult(
        status: asInt(raw['status']),
        // النوع ممكن يبقى طويل (فيديو + كوديك): بنقصه عند الحد اللي يبان.
        type: type.length <= 48 ? type : '${type.substring(0, 48)}…',
        bytes: asInt(raw['bytes']),
        read: asInt(raw['read']),
        ms: asInt(raw['ms']),
        host: facts.host,
        signed: facts.signed,
        ranged: facts.ranged,
        error: (raw['error'] ?? '').toString(),
        head: (raw['head'] ?? '').toString(),
      );
    } catch (_) {
      return null;
    }
  }
}

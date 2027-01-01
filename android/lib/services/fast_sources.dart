import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../format_utils.dart';
import '../models/models.dart';
import 'play_trace.dart';

/// مصدر سريع: فيسبوك أو تيك توك. الطلب واحد، والنتيجة رابط MP4 مباشر
/// بيتشغّل على طول بدل ما المحرك يستخرج الفيديو في عشرات الثواني.
class FastSource {
  const FastSource({
    required this.kind,
    required this.title,
    required this.url,
    this.hdUrl,
    this.sdUrl,
    this.thumbnail,
    this.durationSeconds = 0,
    this.headers = const <String, String>{},
    this.expectedBytes,
  });

  /// facebook_fast أو tiktok_fast.
  final String kind;
  final String title;
  final String url;
  final String? hdUrl;
  final String? sdUrl;
  final String? thumbnail;
  final int durationSeconds;

  /// الحجم المعروف من بيانات الصيغة (يوتيوب): بيستخدم كإجمالي لما الرد
  /// مايجيبش Content-Length، وإلا النسبة كانت بتقف على صفر.
  final int? expectedBytes;

  /// هيدرات لازم تروح مع كل طلب على الرابط ده، وإلا الـCDN بيرد 403.
  final Map<String, String> headers;

  /// الفيديو كـMediaInfo جاهز للمشغّل وللتنزيل المباشر.
  MediaInfo toMediaInfo() => MediaInfo(
    // العنوان من صفحة فيها كيانات HTML: بيتفكّ قبل الواجهة وقبل اسم الملف.
    title: decodeHtmlEntities(title),
    uploader: kind == 'facebook_fast' ? 'Facebook' : 'TikTok',
    source: kind,
    durationSeconds: durationSeconds,
    thumbnailUrl: thumbnail,
    // صف واحد على الأقل دايمًا: الرابط المباشر نفسه. من غيره الشيت بيقول
    // «مفيش فيديو» وهو شايل فيديو جاهز.
    formats: <FormatOption>[
      // كل جودة اتجابت بتتعرض، باسم يوصفها من غير اختصارات ولا أرقام
      // مخترعة: الصفحة بتقول «HD/SD» من غير أبعاد حقيقية، والأبعاد اللي
      // كنا بنحطها (720/360) كانت تخمين. الرقم الحقيقي بييجي من الفحص.
      if (hdUrl != null)
        FormatOption(
          id: '$kind-hd',
          label: 'أعلى جودة',
          sub: 'MP4',
          kind: FormatKind.video,
          hasAudio: true,
          playUrl: hdUrl,
        ),
      if (sdUrl != null && sdUrl != hdUrl)
        FormatOption(
          id: '$kind-sd',
          label: 'جودة أخف',
          sub: 'MP4',
          kind: FormatKind.video,
          hasAudio: true,
          playUrl: sdUrl,
        ),
      if (hdUrl == null && sdUrl == null)
        FormatOption(
          id: kind,
          label: 'فيديو',
          sub: 'MP4',
          kind: FormatKind.video,
          hasAudio: true,
          playUrl: url,
        ),
      // صوت فقط: نفس الستريم، والاستخراج بيحصل على الجهاز بـffmpeg.
      FormatOption(
        id: '$kind-audio',
        label: 'صوت فقط',
        sub: 'M4A',
        kind: FormatKind.audio,
        playUrl: url,
      ),
    ],
  );
}

const String _facebookUa =
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Safari/537.36';
const String _tiktokUa =
    'Mozilla/5.0 (Linux; Android 14; CPH2465) AppleWebKit/537.36 '
    '(KHTML, like Gecko) Chrome/124.0.0.0 Mobile Safari/537.36';

bool isFacebookFastUrl(String url) {
  final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
  if (!(host == 'facebook.com' ||
      host.endsWith('.facebook.com') ||
      host == 'fb.watch' ||
      host.endsWith('.fb.watch'))) {
    return false;
  }
  // fb.watch رابط قصير دايمًا لفيديو: مساره مالوش معنى.
  if (host == 'fb.watch' || host.endsWith('.fb.watch')) return true;
  final path = Uri.tryParse(url.trim())?.path ?? '';
  // الشيت والريل والفيديو المباشر. أي مسار تاني على فيسبوك (بروفايل،
  // بوست) بيمشي على المحرك زي الأول.
  return path.contains('/share/v/') ||
      path.contains('/share/r/') ||
      path.contains('/videos/') ||
      path.contains('/watch') ||
      path.contains('/reel/') ||
      path.contains('/video/');
}

bool isTikTokFastUrl(String url) {
  final host = Uri.tryParse(url.trim())?.host.toLowerCase() ?? '';
  return host == 'tiktok.com' ||
      host.endsWith('.tiktok.com') ||
      host == 'vm.tiktok.com' ||
      host == 'vt.tiktok.com';
}

/// فكّ الحروف المستشفة في JSON المضمّن في HTML: \/ و \u0025 وغيرهما.
String unescapeJsonString(String raw) {
  var out = raw.replaceAll(r'\/', '/').replaceAll('&amp;', '&');
  out = out.replaceAllMapped(RegExp(r'\\u([0-9a-fA-F]{4})'), (match) {
    final code = int.tryParse(match.group(1)!, radix: 16);
    return code == null ? match.group(0)! : String.fromCharCode(code);
  });
  return out;
}

String? _firstMatch(String html, List<String> keys) {
  for (final key in keys) {
    final pattern = RegExp('"' + RegExp.escape(key) + r'"\s*:\s*"((?:[^"\\]|\\.)*)"');
    final match = pattern.firstMatch(html);
    if (match == null) continue;
    final value = unescapeJsonString(match.group(1) ?? '');
    if (value.startsWith('http')) return value;
  }
  return null;
}

String? _metaContent(String html, String property) {
  final pattern = RegExp(
    '<meta[^>]+(?:property|name)="' + RegExp.escape(property) + r'"[^>]+content="([^"]*)"',
    caseSensitive: false,
  );
  final match = pattern.firstMatch(html);
  final value = match?.group(1)?.trim();
  return value == null || value.isEmpty ? null : unescapeJsonString(value);
}

/// روابط MP4 المباشرة في صفحة فيسبوك: HD الأول وبعده SD.
({String? hd, String? sd}) facebookMp4Urls(String html) {
  final hd = _firstMatch(html, <String>[
    'browser_native_hd_url',
    'playable_url_quality_hd',
    'progressive_url',
    'hd_src',
    'base_url',
  ]);
  final sd = _firstMatch(html, <String>[
    'browser_native_sd_url',
    'playable_url',
    'sd_src',
    'base_url',
  ]);
  return (hd: hd, sd: sd);
}

/// بيانات فيديو تيك توك من __UNIVERSAL_DATA_FOR_REHYDRATION__.
class TikTokData {
  const TikTokData({
    required this.title,
    required this.url,
    this.thumbnail,
    this.durationSeconds = 0,
  });

  final String title;
  final String url;
  final String? thumbnail;
  final int durationSeconds;
}

Map<String, dynamic>? _decodeJson(String raw) {
  try {
    final decoded = jsonDecode(raw);
    return decoded is Map<String, dynamic> ? decoded : null;
  } catch (_) {
    return null;
  }
}

TikTokData? parseTikTokHtml(String html) {
  final match = RegExp(
    r'<script[^>]+id="__UNIVERSAL_DATA_FOR_REHYDRATION__"[^>]*>([\s\S]*?)</script>',
  ).firstMatch(html);
  if (match == null) return null;
  final root = _decodeJson(match.group(1)!.trim());
  if (root == null) return null;
  final scope = root['__DEFAULT_SCOPE__'];
  if (scope is! Map) return null;
  final detail = scope['webapp.video-detail'];
  if (detail is! Map) return null;
  final info = detail['itemInfo'];
  if (info is! Map) return null;
  final item = info['itemStruct'];
  if (item is! Map) return null;
  final video = item['video'];
  if (video is! Map) return null;
  // playAddr هو اللي بيتشغّل في المتصفح؛ downloadAddr احتياطي.
  final play = (video['playAddr'] ?? '').toString();
  final download = (video['downloadAddr'] ?? '').toString();
  final url = play.startsWith('http')
      ? play
      : (download.startsWith('http') ? download : '');
  if (url.isEmpty) return null;
  final bitrates = video['bitrateInfo'];
  String best = url;
  if (bitrates is List) {
    for (final entry in bitrates) {
      if (entry is! Map) continue;
      final addr = entry['PlayAddr'];
      if (addr is Map) {
        final list = addr['UrlList'];
        if (list is List && list.isNotEmpty) {
          final candidate = list.first.toString();
          if (candidate.startsWith('http')) best = candidate;
        }
      }
    }
  }
  final cover = video['cover'];
  final desc = (item['desc'] ?? '').toString();
  final duration = item['video'] is Map && video['duration'] is num
      ? (video['duration'] as num).toInt()
      : 0;
  return TikTokData(
    title: desc.isEmpty ? 'فيديو تيك توك' : desc,
    url: best,
    thumbnail: cover is String && cover.startsWith('http') ? cover : null,
    durationSeconds: duration,
  );
}

/// نتيجة طلب واحد: الجسم والهيدرات اللي لازم ترجع مع الروابط.
class _Page {
  const _Page(this.body, this.cookie);

  final String body;
  final String? cookie;
}

Future<_Page?> _fetch(String url, String userAgent) async {
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 4);
  final cookies = <String>[];
  try {
    var target = Uri.parse(url);
    // إعادة التوجيه بإيدينا: كل قفزة (vm.tiktok.com -> tiktok.com) بترجّع
    // Set-Cookie، والكوكي اللي بيقع في القفزة الأولى هو اللي الـCDN بيطلبه.
    for (var hop = 0; hop < 5; hop++) {
      final request = await client
          .getUrl(target)
          .timeout(const Duration(seconds: 4));
      request.followRedirects = false;
      request.headers.set(HttpHeaders.userAgentHeader, userAgent);
      request.headers.set(
        HttpHeaders.acceptHeader,
        'text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8',
      );
      request.headers.set(HttpHeaders.acceptLanguageHeader, 'en-US,en;q=0.9');
      request.headers.set('Sec-Fetch-Dest', 'document');
      request.headers.set('Sec-Fetch-Mode', 'navigate');
      request.headers.set('Sec-Fetch-Site', 'none');
      request.headers.set('Sec-Fetch-User', '?1');
      request.headers.set('Upgrade-Insecure-Requests', '1');
      if (cookies.isNotEmpty) {
        request.headers.set(HttpHeaders.cookieHeader, cookies.join('; '));
      }
      final response = await request.close().timeout(const Duration(seconds: 4));
      response.headers.forEach((name, values) {
        if (name.toLowerCase() != 'set-cookie') return;
        for (final value in values) {
          final pair = value.split(';').first.trim();
          if (pair.isEmpty) continue;
          final key = pair.split('=').first;
          cookies.removeWhere((item) => item.split('=').first == key);
          cookies.add(pair);
        }
      });
      final location = response.headers.value(HttpHeaders.locationHeader);
      final redirect = response.isRedirect && location != null;
      if (redirect) {
        // جسم القفزة بيتقرأ ويتقفل، والطلب الجاي على العنوان الجديد.
        await response.drain<void>();
        target = target.resolve(location);
        continue;
      }
      if (response.statusCode < 200 || response.statusCode >= 400) return null;
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(const Duration(seconds: 4));
      return _Page(body, cookies.isEmpty ? null : cookies.join('; '));
    }
    return null;
  } catch (_) {
    return null;
  } finally {
    client.close(force: true);
  }
}

/// كاش الجلسة: نفس الرابط بيتفتح مرتين (شيت ثم شيت) من غير طلب تاني.
final Map<String, FastSource> _fastCache = <String, FastSource>{};

/// مفتاح الكاش: المضيف والبروتوكول بحروف صغيرة، والمسار والاستعلام زي ما
/// هم. تحويل الرابط كله لحروف صغيرة كان بيخلّي fb.watch/A1b2 وfb.watch/a1B2
/// نفس المفتاح، فكود قصير بيتخدّم بدل التاني.
String _cacheKey(String url) => fastCacheKey(url);

/// نسخة عامة للاختبار: نفس مفتاح الكاش بالحرف.
String fastCacheKey(String url) {
  final trimmed = url.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) return trimmed;
  final query = uri.hasQuery ? '?${uri.query}' : '';
  return '${uri.scheme.toLowerCase()}://${uri.host.toLowerCase()}${uri.path}$query';
}

/// فحص سريع: بيرجّع null لو مافيش نتيجة، والمتصل بيسقط على المحرك بصمت.
Future<FastSource?> fastProbe(String url, void Function(String event, Map<String, String> fields) trace) async {
  final started = DateTime.now();
  String elapsed() => '${DateTime.now().difference(started).inMilliseconds}';
  // طابع مرحلة على نفس trace المشترك: من غير كده التقرير بيوري المدة
  // الكلية من غير ما يقول أي جزء خدها.
  PlayTrace.instance.log('PHASE', fields: <String, String>{'name': 'fast_probe_start'});
  final cached = _fastCache[_cacheKey(url)];
  if (cached != null) {
    trace('FAST_CACHE', <String, String>{
      'source': cached.kind,
      'hit': '1',
      'ms': '0',
    });
    return cached;
  }
  if (isFacebookFastUrl(url)) {
    final page = await _fetch(url, _facebookUa);
    if (page == null) {
      trace('FACEBOOK_FAST', <String, String>{'source': 'facebook_fast', 'ok': '0', 'ms': elapsed(), 'reason': 'http'});
      PlayTrace.instance.log('PHASE', fields: <String, String>{
        'name': 'facebook_fast_end',
        'ok': '0',
        'ms': elapsed(),
        'reason': 'http',
      });
      return null;
    }
    final urls = facebookMp4Urls(page.body);
    final chosen = urls.hd ?? urls.sd;
    if (chosen == null) {
      trace('FACEBOOK_FAST', <String, String>{'source': 'facebook_fast', 'ok': '0', 'ms': elapsed(), 'reason': 'no_mp4'});
      return null;
    }
    trace('FACEBOOK_FAST', <String, String>{'source': 'facebook_fast', 'ok': '1', 'ms': elapsed(), 'reason': urls.hd != null ? 'hd' : 'sd'});
    PlayTrace.instance.log('PHASE', fields: <String, String>{
      'name': 'facebook_fast_end',
      'ok': '1',
      'ms': elapsed(),
      'reason': urls.hd != null ? 'hd' : 'sd',
    });
    final facebook = FastSource(
      kind: 'facebook_fast',
      title: _metaContent(page.body, 'og:title') ?? 'فيديو فيسبوك',
      url: chosen,
      hdUrl: urls.hd,
      sdUrl: urls.sd,
      thumbnail: _metaContent(page.body, 'og:image'),
      headers: const <String, String>{'User-Agent': _facebookUa},
    );
    _fastCache[_cacheKey(url)] = facebook;
    return facebook;
  }
  if (isTikTokFastUrl(url)) {
    final page = await _fetch(url, _tiktokUa);
    if (page == null) {
      trace('TIKTOK_FAST', <String, String>{'source': 'tiktok_fast', 'ok': '0', 'ms': elapsed(), 'reason': 'http'});
      return null;
    }
    final data = parseTikTokHtml(page.body);
    if (data == null) {
      trace('TIKTOK_FAST', <String, String>{'source': 'tiktok_fast', 'ok': '0', 'ms': elapsed(), 'reason': 'no_json'});
      return null;
    }
    trace('TIKTOK_FAST', <String, String>{'source': 'tiktok_fast', 'ok': '1', 'ms': elapsed(), 'reason': 'json'});
    final tiktok = FastSource(
      kind: 'tiktok_fast',
      title: data.title,
      url: data.url,
      thumbnail: data.thumbnail,
      durationSeconds: data.durationSeconds,
      // من غير الكوكي والـReferer الـCDN بيرد 403.
      headers: <String, String>{
        'User-Agent': _tiktokUa,
        'Referer': 'https://www.tiktok.com/',
        if (page.cookie != null) 'Cookie': page.cookie!,
      },
    );
    _fastCache[_cacheKey(url)] = tiktok;
    return tiktok;
  }
  return null;
}

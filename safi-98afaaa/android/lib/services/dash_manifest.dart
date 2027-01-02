import 'dart:async';
import 'dart:io';

import '../models/models.dart';

/// فيديو وصوت اتجمعوا من نفس رد InnerTube، ومعاهم نطاقات البايت اللي
/// بتخلي الرابط التدريجي يتقرأ كـDASH.
class DashPick {
  const DashPick({required this.videos, required this.audio});

  /// كل الجودات المتاحة بترتيب معدل البت: المشغّل بيختار بينها بنفسه
  /// (ABR) بدل ما يتقفل على 720p.
  final List<FormatOption> videos;
  final FormatOption audio;

  /// أعلى جودة: بترسم الاسم اللي بيتعرض في المشغّل.
  FormatOption get video => videos.last;
}

/// أول itag من القايمة، بشرط إنه MP4 وبكوديك H.264 ومعاه النطاقين.
bool _playableDash(FormatOption option) =>
    option.playUrl != null &&
    option.playUrl!.trim().isNotEmpty &&
    option.mimeType == 'video/mp4' &&
    option.codec == 'avc1' &&
    option.initRange.isNotEmpty &&
    option.indexRange.isNotEmpty;

/// اختيار زوج DASH: أفضل H.264/MP4 بحد أقصى 720p، وأفضل صوت M4A/AAC.
///
/// السبب في السقف: 720p هي اللي بتفتح في أقل من ثانيتين على شبكة الموبايل؛
/// 1080p بتزود زمن أول إطار من غير فرق يستاهل عند المشاهدة السريعة.
DashPick? dashPickFor(List<FormatOption> formats) {
  final videos = <FormatOption>[];
  for (final option in formats) {
    if (option.kind != FormatKind.video) continue;
    if (!_playableDash(option)) continue;
    final height = option.height ?? 0;
    if (height > 720) continue;
    videos.add(option);
  }
  if (videos.isEmpty) return null;
  // ABR محتاج ترتيب واضح: من الأقل معدل بت للأعلى.
  videos.sort((a, b) {
    final byBandwidth = (a.bandwidth ?? 0).compareTo(b.bandwidth ?? 0);
    if (byBandwidth != 0) return byBandwidth;
    // نفس معدل البت: الأصغر الأول، فالترتيب ثابت ومش عشوائي.
    return (a.height ?? 0).compareTo(b.height ?? 0);
  });
  FormatOption? audio;
  for (final option in formats) {
    if (option.kind != FormatKind.audio) continue;
    if (option.playUrl == null || option.playUrl!.trim().isEmpty) continue;
    if (!option.mimeType.startsWith('audio/mp4')) continue;
    if (option.initRange.isEmpty || option.indexRange.isEmpty) continue;
    // 140 قبل 139: نفس الكوديك بمعدل بت أعلى.
    if (option.itag == '140') {
      audio = option;
      break;
    }
    if (option.itag == '139' && audio == null) audio = option;
    audio ??= option;
  }
  if (audio == null) return null;
  return DashPick(videos: videos, audio: audio);
}

/// سبب عدم بناء مانيفست DASH، بكلمة واحدة تظهر في الأثر.
///
/// من غير ده «اتخطّى» بتبقى غير مرئية، وده اللي خلّى فيديو واحد يروح على
/// التجهيز وإحنا فاكرين إن المسار شغّال.
String dashSkipReason(List<FormatOption> formats) {
  var adaptive = 0;
  var h264 = 0;
  var ranged = 0;
  var audio = 0;
  for (final option in formats) {
    final url = option.playUrl ?? '';
    if (url.isEmpty) continue;
    if (option.kind == FormatKind.audio) {
      audio += 1;
      continue;
    }
    adaptive += 1;
    if (option.mimeType == 'video/mp4' && option.codec == 'avc1') {
      h264 += 1;
      if (option.initRange.isNotEmpty && option.indexRange.isNotEmpty) {
        ranged += 1;
      }
    }
  }
  if (adaptive == 0) return 'no_adaptive';
  if (h264 == 0) return 'wrong_codec';
  if (ranged == 0) return 'no_ranges';
  if (audio == 0) return 'no_pair';
  return 'unknown';
}

String _xml(String value) => value
    .replaceAll('&', '&amp;')
    .replaceAll('<', '&lt;')
    .replaceAll('>', '&gt;')
    .replaceAll('"', '&quot;');

/// مانيفست DASH صغير: تمثيل واحد للفيديو وواحد للصوت، وكل واحد بيشاور على
/// الرابط المباشر ونطاقاته. المشغّل بيعمل الدمج بنفسه.
String buildDashManifest({
  required DashPick pick,
  required int durationSeconds,
}) {
  final seconds = durationSeconds <= 0 ? 1 : durationSeconds;
  final audio = pick.audio;
  final video = pick.video;
  String representation(FormatOption option, String id, {bool isVideo = false}) {
    final bandwidth = option.bandwidth ?? 1;
    final attrs = StringBuffer()
      ..write('id="$id"')
      ..write(' bandwidth="$bandwidth"')
      ..write(' codecs="${_xml(option.codecs)}"');
    if (isVideo) {
      attrs.write(' width="${option.height == null ? 1280 : ((option.height! * 16) / 9).round()}"');
      attrs.write(' height="${option.height ?? 720}"');
    }
    return '<Representation $attrs>'
        '<BaseURL>${_xml(option.playUrl ?? '')}</BaseURL>'
        '<SegmentBase indexRange="${_xml(option.indexRange)}" indexRangeExact="true">'
        '<Initialization range="${_xml(option.initRange)}"/>'
        '</SegmentBase>'
        '</Representation>';
  }

  return '<?xml version="1.0" encoding="utf-8"?>'
      '<MPD xmlns="urn:mpeg:dash:schema:mpd:2011" '
      'profiles="urn:mpeg:dash:profile:isoff-on-demand:2011" '
      'type="static" mediaPresentationDuration="PT${seconds}S" '
      'minBufferTime="PT2S">'
      '<Period>'
      '<AdaptationSet mimeType="${_xml(video.mimeType)}" segmentAlignment="true" startWithSAP="1">'
      '${pick.videos.map((option) => representation(option, 'safi-v-${option.itag}', isVideo: true)).join()}'
      '</AdaptationSet>'
      '<AdaptationSet mimeType="${_xml(audio.mimeType)}" segmentAlignment="true" startWithSAP="1">'
      '${representation(audio, 'safi-a')}'
      '</AdaptationSet>'
      '</Period>'
      '</MPD>';
}

/// بيكتب المانيفست في كاش التطبيق ويرجّع مساره، أو null لو الكتابة فشلت.
Future<String?> writeDashManifest(
  DashPick pick,
  int durationSeconds,
) async {
  try {
    final dir = Directory.systemTemp;
    final file = File(
      '${dir.path}/safi-${DateTime.now().microsecondsSinceEpoch}.mpd',
    );
    await file.writeAsString(
      buildDashManifest(pick: pick, durationSeconds: durationSeconds),
      flush: true,
    );
    return file.path;
  } catch (_) {
    return null;
  }
}

/// سيرفر محلي صغير بيقدّم المانيفست على 127.0.0.1.
///
/// ليه مش ملف؟ المشغّل بياخد هيدرات وUser-Agent مع الطلب لما يبقى HTTP،
/// وده اللي بيخلّي روابط googlevideo ترجع 200 بدل 403 على أجهزة كتير.
class DashManifestHost {
  HttpServer? _server;
  String? _url;

  String? get url => _url;

  Future<String?> start(String manifest) async {
    await close();
    try {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      _server = server;
      unawaited(() async {
        await for (final request in server) {
          try {
            request.response.headers.contentType = ContentType(
              'application',
              'dash+xml',
              charset: 'utf-8',
            );
            request.response.write(manifest);
            await request.response.close();
          } catch (_) {
            // طلب اتقطع: السيرفر بيفضل شغّال لباقي الطلبات.
          }
        }
      }());
      _url = 'http://127.0.0.1:${server.port}/safi.mpd';
      return _url;
    } catch (_) {
      await close();
      return null;
    }
  }

  Future<void> close() async {
    final server = _server;
    _server = null;
    _url = null;
    if (server == null) return;
    try {
      await server.close(force: true);
    } catch (_) {
      // مقفول خلاص.
    }
  }
}

import 'dart:io';

import '../models/models.dart';

/// فيديو وصوت اتجمعوا من نفس رد InnerTube، ومعاهم نطاقات البايت اللي
/// بتخلي الرابط التدريجي يتقرأ كـDASH.
class DashPick {
  const DashPick({required this.video, required this.audio});

  final FormatOption video;
  final FormatOption audio;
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
  FormatOption? video;
  for (final option in formats) {
    if (option.kind != FormatKind.video) continue;
    if (!_playableDash(option)) continue;
    final height = option.height ?? 0;
    if (height > 720) continue;
    if (video == null || (option.height ?? 0) > (video.height ?? 0)) {
      video = option;
    }
  }
  if (video == null) return null;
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
  return DashPick(video: video, audio: audio);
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
  final video = pick.video;
  final audio = pick.audio;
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
      '${representation(video, 'safi-v', isVideo: true)}'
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

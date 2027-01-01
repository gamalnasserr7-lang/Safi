/// حفظ نص الترجمة وترجمتها كملف من التنزيلات.
///
/// المحتوى نفسه بيتحسب هنا (عنوان + سطور معلومات + فقرات متصلة)، والكتابة
/// الفعلية في أندرويد (PDF أو نص) عشان العربي يطلع متصل.
library;

import 'package:flutter/services.dart';

import 'subtitles.dart';

class SubtitleExportResult {
  const SubtitleExportResult({required this.ok, this.name = '', this.folder = ''});

  final bool ok;
  final String name;
  final String folder;
}

const MethodChannel _channel = MethodChannel('safi/ytdlp');

/// سطور المعلومات اللي بتتحط تحت العنوان.
List<String> exportMetaLines({
  String? channelName,
  String? duration,
  String? language,
  String? url,
  DateTime? savedAt,
}) {
  final lines = <String>[];
  if ((channelName ?? '').trim().isNotEmpty) lines.add(channelName!.trim());
  if ((duration ?? '').trim().isNotEmpty) lines.add('المدة: ${duration!.trim()}');
  if ((language ?? '').trim().isNotEmpty) lines.add('اللغة: ${language!.trim()}');
  if ((url ?? '').trim().isNotEmpty) lines.add(url!.trim());
  final date = savedAt ?? DateTime.now();
  String two(int value) => value.toString().padLeft(2, '0');
  lines.add('${date.year}-${two(date.month)}-${two(date.day)}');
  return lines;
}

/// بيحفظ النص كـPDF. النص العادي بيتعرض ويتنسخ جوّه التطبيق، مش كملف.
Future<SubtitleExportResult> exportSubtitleDocument({
  required String title,
  required List<Cue> cues,
  List<String> meta = const <String>[],
}) async {
  final paragraphs = narrativeParagraphs(cues);
  if (paragraphs.isEmpty) return const SubtitleExportResult(ok: false);
  try {
    final answer = await _channel.invokeMapMethod<String, Object?>(
      'exportSubtitle',
      <String, Object?>{
        'title': title,
        'meta': meta,
        'paragraphs': paragraphs,
      },
    );
    return SubtitleExportResult(
      ok: (answer?['ok'] as String?) == '1',
      name: (answer?['name'] as String?) ?? '',
      folder: (answer?['folder'] as String?) ?? '',
    );
  } on PlatformException {
    return const SubtitleExportResult(ok: false);
  } on MissingPluginException {
    return const SubtitleExportResult(ok: false);
  }
}

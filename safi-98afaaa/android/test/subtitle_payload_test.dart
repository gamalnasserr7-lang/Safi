import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';

/// نفس شكل اللي yt-dlp بيرجّعه من `--dump-json` لفيديو فيه ترجمات:
/// `subtitles` للترجمات المنشورة و`automatic_captions` للتلقائية، وكل
/// لغة عبارة عن قايمة فيها عنصر فيه ext و url و name.
const String _dumpJsonSample = '''
{
  "id": "dQw4w9WgXcQ",
  "title": "فيديو فيه ترجمات",
  "subtitles": {
    "ar": [
      {"ext": "vtt", "url": "https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=ar", "name": "العربية"}
    ],
    "en": [
      {"ext": "vtt", "url": "https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=en", "name": "English"}
    ]
  },
  "automatic_captions": {
    "ar": [
      {"ext": "vtt", "url": "https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=ar&kind=asr", "name": "Arabic (auto)"}
    ],
    "de": [
      {"ext": "vtt", "url": "https://www.youtube.com/api/timedtext?v=dQw4w9WgXcQ&lang=de&kind=asr", "name": "German (auto)"}
    ]
  }
}
''';

void main() {
  final payload = jsonDecode(_dumpJsonSample) as Map<String, dynamic>;

  test('قايمة الترجمات بتتقرا من الحقل الخام زي ما المحرك بيرجّعه', () {
    // نفس التجميع اللي بيعمله المحرك على أندرويد: منشور الأول وبعدين تلقائي.
    final tracks = <Map<String, dynamic>>[];
    final seen = <String>{};
    void collect(Object? source, bool automatic) {
      if (source is! Map) return;
      for (final entry in source.entries) {
        final code = entry.key as String;
        if (!seen.add(code)) continue;
        final list = entry.value as List;
        final first = list.first as Map;
        tracks.add(<String, dynamic>{
          'code': code,
          'name': first['name'] ?? code,
          'auto': automatic,
          'url': first['url'] ?? '',
        });
      }
    }

    collect(payload['subtitles'], false);
    collect(payload['automatic_captions'], true);

    final parsed = subtitleTracksFromPayload(tracks);
    expect(parsed, isNotNull);
    expect(parsed!.map((track) => track.code).toList(), <String>['ar', 'en', 'de']);
    expect(parsed.first.name, 'العربية');
    expect(parsed.first.auto, isFalse);
    expect(parsed.last.auto, isTrue);
    expect(parsed.first.url, contains('timedtext'));
  });

  test('قايمة فاضية مش زي حقل مش موجود', () {
    expect(subtitleTracksFromPayload(const <dynamic>[]), isEmpty);
    expect(subtitleTracksFromPayload(null), isNull);
  });

  group('سبب ضياع الترجمات قبل كده', () {
    MediaInfo mediaWithSubs() => MediaInfo(
          title: 'فيديو',
          uploader: 'قناة',
          source: 'youtube',
          durationSeconds: 100,
          formats: const <FormatOption>[
            FormatOption(id: 'a', label: '720p', sub: '', kind: FormatKind.video, height: 720),
          ],
          subtitles: const <SubtitleTrack>[
            SubtitleTrack(code: 'ar', name: 'العربية', url: 'https://x/ar.vtt'),
            SubtitleTrack(code: 'en', name: 'English', url: 'https://x/en.vtt'),
          ],
        );

    test('حدث تحديث جودات من غير ترجمات مايمسحش الترجمات', () {
      final media = mediaWithSubs();
      final merged = mergeFormatsEvent(media, <String, dynamic>{
        'formats': <dynamic>[
          <String, dynamic>{'id': 'b', 'label': '1080p', 'sub': '', 'kind': 'video', 'height': 1080},
        ],
        'limited': false,
      });
      expect(merged.formats.single.label, '1080p');
      expect(merged.subtitles.length, 2);
      expect(merged.subtitles.first.code, 'ar');
    });

    test('حدث فيه ترجمات بيحدّثها', () {
      final merged = mergeFormatsEvent(mediaWithSubs(), <String, dynamic>{
        'formats': <dynamic>[],
        'subtitles': <dynamic>[
          <String, dynamic>{'code': 'ar', 'name': 'العربية', 'auto': true, 'url': 'https://x/ar2.vtt'},
        ],
      });
      expect(merged.subtitles.single.code, 'ar');
      expect(merged.subtitles.single.auto, isTrue);
    });

    test('حدث جودات مابيغيّرش «إحنا متأكدين من الترجمات»', () {
      // الفيديو لسه مش متأكدين من ترجماته: حدث جودات عادي ممنوع يخلّي
      // الشيت يقول «مفيش ترجمة في الفيديو ده» على العميا.
      final unknown = MediaInfo(
        title: 'x',
        uploader: 'y',
        source: 'youtube',
        durationSeconds: 10,
        captionsChecked: false,
      );
      final merged = mergeFormatsEvent(unknown, <String, dynamic>{
        'formats': <dynamic>[
          <String, dynamic>{'id': 'b', 'label': '1080p', 'sub': '', 'kind': 'video', 'height': 1080},
        ],
      });
      expect(merged.captionsChecked, isFalse);
      expect(merged.subtitles, isEmpty);

      // وفيديو متأكد إن مفيهوش ترجمة بيفضل متأكد.
      final checked = MediaInfo(
        title: 'x',
        uploader: 'y',
        source: 'youtube',
        durationSeconds: 10,
        captionsChecked: true,
      );
      expect(
        mergeFormatsEvent(checked, <String, dynamic>{'formats': <dynamic>[]}).captionsChecked,
        isTrue,
      );

      // وحدث بيرجّع ترجمات: الحالة بتبقى «متأكدين» لأن القايمة وصلت.
      final withTracks = mergeFormatsEvent(unknown, <String, dynamic>{
        'subtitles': <dynamic>[
          <String, dynamic>{'code': 'ar', 'name': 'العربية'},
        ],
      });
      expect(withTracks.captionsChecked, isTrue);
    });
  });
}

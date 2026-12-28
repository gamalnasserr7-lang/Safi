import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';

/// التشغيل المبكّر: بنشغّل أول رابط فيه صورة وصوت من رد /player، ومابنشغّلش
/// فيديو من غير صوت أبدًا.
void main() {
  test('بياخد أعلى progressive فيه صورة وصوت', () {
    final early = earlyStream(<String, Object?>{
      'formats': <Object?>[
        <String, Object?>{'url': 'https://x/360', 'mimeType': 'video/mp4; codecs="avc1"', 'height': 360, 'qualityLabel': '360p'},
        <String, Object?>{'url': 'https://x/720', 'mimeType': 'video/mp4; codecs="avc1"', 'height': 720, 'qualityLabel': '720p'},
      ],
      'adaptiveFormats': <Object?>[
        <String, Object?>{'url': 'https://x/1080', 'mimeType': 'video/mp4; codecs="avc1"', 'height': 1080},
      ],
    });
    expect(early, isNotNull);
    expect(early!.url, 'https://x/720');
    expect(early.label, '720p');
  });

  test('adaptive لوحده (فيديو من غير صوت) مايتشغّلش', () {
    final early = earlyStream(<String, Object?>{
      'adaptiveFormats': <Object?>[
        <String, Object?>{'url': 'https://x/v', 'mimeType': 'video/mp4; codecs="avc1"', 'height': 1080},
        <String, Object?>{'url': 'https://x/a', 'mimeType': 'audio/mp4; codecs="mp4a"'},
      ],
    });
    expect(early, isNull);
  });

  test('صوت لوحده أو رابط فاضي مايتشغّلش', () {
    expect(
      earlyStream(<String, Object?>{
        'formats': <Object?>[
          <String, Object?>{'url': 'https://x/a', 'mimeType': 'audio/mp4; codecs="mp4a"'},
        ],
      }),
      isNull,
    );
    expect(
      earlyStream(<String, Object?>{
        'formats': <Object?>[
          <String, Object?>{'url': '', 'mimeType': 'video/mp4'},
        ],
      }),
      isNull,
    );
    expect(earlyStream(null), isNull);
  });

  test('رد /player كامل: الرابط المبكّر والترجمات في نفس القراءة', () {
    final payload = jsonEncode(<String, Object?>{
      'videoDetails': <String, Object?>{
        'title': 'طريقة عمل القهوة',
        'author': 'قناة طبخ',
        'lengthSeconds': '225',
        'thumbnail': <String, Object?>{
          'thumbnails': <Object?>[
            <String, Object?>{'url': 'https://i/x.jpg'},
          ],
        },
      },
      'captions': <String, Object?>{
        'playerCaptionsTracklistRenderer': <String, Object?>{
          'captionTracks': <Object?>[
            <String, Object?>{'languageCode': 'ar', 'baseUrl': 'https://www.youtube.com/api/timedtext?v=1&lang=ar', 'name': <String, Object?>{'simpleText': 'العربية'}},
          ],
        },
      },
      'streamingData': <String, Object?>{
        'formats': <Object?>[
          <String, Object?>{'url': 'https://x/360', 'mimeType': 'video/mp4', 'height': 360, 'qualityLabel': '360p'},
        ],
      },
    });
    final player = InnerTube.parsePlayer(payload);
    expect(player, isNotNull);
    expect(player!.streamUrl, 'https://x/360');
    expect(player.streamLabel, '360p');
    expect(player.subtitles.length, 1);
    expect(player.subtitles.first.code, 'ar');
  });
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';

/// التشغيل المبكّر: بنشغّل أول رابط فيه صورة وصوت من رد /player، ومابنشغّلش
/// فيديو من غير صوت أبدًا.
void main() {
  codecTests();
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

  test('adaptive لوحده: فيديو صامت بدل شاشة واقفة', () {
    // قبل كده كنا بنرجّع null ونستنى المحرك. لما المحرك يفشل، النتيجة كانت
    // صفر جودات ومافيش تشغيل. دلوقتي بنشغّل أعلى فيديو صامت، والمانيفست
    // (DASH/HLS) لو موجود بيبقى الأول لأنه بيجيب الصوت والصورة مع بعض.
    final early = earlyStream(<String, Object?>{
      'adaptiveFormats': <Object?>[
        <String, Object?>{'url': 'https://x/v', 'mimeType': 'video/mp4; codecs="avc1"', 'height': 1080},
        <String, Object?>{'url': 'https://x/a', 'mimeType': 'audio/mp4; codecs="mp4a"'},
      ],
    });
    expect(early, isNotNull);
    expect(early!.url, 'https://x/v');
    expect(early.kind, 'videoOnly');
    expect(early.silent, isTrue);
  });

  test('المانيفست مالوش جودة نعرضها: التسمية فاضية', () {
    // الشارة في المشغّل بتعرض التسمية زي ما هي، وكلمة HLS أو DASH إنجليزية
    // ومابتقولش للمستخدم حاجة عن جودة الفيديو. المانيفست بيختار الجودة وقت
    // التشغيل، فالأمان إننا مانعرضش تسمية أصلًا.
    final dash = earlyStream(<String, Object?>{
      'dashManifestUrl': 'https://manifest.googlevideo.com/dash/x.mpd',
    });
    expect(dash, isNotNull);
    expect(dash!.kind, 'dash');
    expect(dash.label, isEmpty);

    final hls = earlyStream(<String, Object?>{
      'hlsManifestUrl': 'https://manifest.googlevideo.com/hls/x.m3u8',
    });
    expect(hls, isNotNull);
    expect(hls!.kind, 'hls');
    expect(hls.label, isEmpty);

    // الملف الواحد فيه جودة معروفة، فالتسمية بتفضل زي ما هي.
    final progressive = earlyStream(<String, Object?>{
      'formats': <Object?>[
        <String, Object?>{'url': 'https://x/360', 'mimeType': 'video/mp4', 'height': 360, 'qualityLabel': '360p'},
      ],
    });
    expect(progressive!.label, '360p');
  });

  test('صوت لوحده في adaptive: مفيش تشغيل', () {
    final early = earlyStream(<String, Object?>{
      'adaptiveFormats': <Object?>[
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

/// 88: الكوديك. الفشل بعد تحميل ناجح غالبًا كوديك مش مدعوم، فبنفضّل H.264.
void codecTests() {
  test('فيديو بس: H.264 بيغلب av01 حتى لو أوطى', () {
    final early = earlyStream(<String, Object?>{
      'adaptiveFormats': <Object?>[
        <String, Object?>{
          'url': 'https://x/av01-2160',
          'mimeType': 'video/mp4; codecs="av01.0.08M.08"',
          'height': 2160,
        },
        <String, Object?>{
          'url': 'https://x/avc1-1080',
          'mimeType': 'video/mp4; codecs="avc1.640028"',
          'height': 1080,
        },
      ],
    });
    expect(early, isNotNull);
    expect(early!.url, 'https://x/avc1-1080');
    expect(early.codec, 'avc1');
  });

  test('مفيش H.264: الأعلى زي الأول، والكوديك بيتسجل', () {
    final early = earlyStream(<String, Object?>{
      'adaptiveFormats': <Object?>[
        <String, Object?>{
          'url': 'https://x/vp9-1440',
          'mimeType': 'video/webm; codecs="vp9"',
          'height': 1440,
        },
        <String, Object?>{
          'url': 'https://x/av01-1080',
          'mimeType': 'video/mp4; codecs="av01.0.08M.08"',
          'height': 1080,
        },
      ],
    });
    expect(early!.url, 'https://x/vp9-1440');
    expect(early.codec, 'vp9');
  });

  test('كوديك من mimeType', () {
    expect(codecFromMime('video/mp4; codecs="avc1.640028"'), 'avc1');
    expect(codecFromMime('video/webm; codecs="vp09.00.10.08"'), 'vp9');
    expect(codecFromMime('video/mp4; codecs="av01.0.05M.08"'), 'av01');
    expect(codecFromMime('video/mp4'), 'avc1');
    expect(codecFromMime(null), '');
  });
}

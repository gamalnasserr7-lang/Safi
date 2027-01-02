import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';
import 'package:safi_app/services/subtitles.dart';

String _player({
  List<Map<String, Object?>> tracks = const <Map<String, Object?>>[],
  List<Map<String, Object?>> translations = const <Map<String, Object?>>[],
}) =>
    jsonEncode(<String, Object?>{
      'videoDetails': <String, Object?>{'title': 'فيديو', 'lengthSeconds': '60'},
      'captions': <String, Object?>{
        'playerCaptionsTracklistRenderer': <String, Object?>{
          'captionTracks': tracks,
          'translationLanguages': translations,
        },
      },
    });

void main() {
  test('ترجمة مرفوعة وتلقائية: المرفوعة بتتعرض والتلقائية بتتشال', () {
    final player = InnerTube.parsePlayer(_player(tracks: <Map<String, Object?>>[
      <String, Object?>{'languageCode': 'ar', 'kind': 'asr', 'baseUrl': 'https://t?lang=ar&kind=asr', 'name': <String, Object?>{'simpleText': 'العربية (تلقائي)'}},
      <String, Object?>{'languageCode': 'ar', 'baseUrl': 'https://t?lang=ar', 'name': <String, Object?>{'simpleText': 'العربية'}},
    ]));
    expect(player, isNotNull);
    final usable = usableSubtitleTracks(player!.subtitles);
    expect(usable.length, 1);
    expect(usable.first.auto, isFalse);
    expect(usable.first.name, 'العربية');
  });

  test('لغات متعددة بتفضل كلها', () {
    final player = InnerTube.parsePlayer(_player(tracks: <Map<String, Object?>>[
      <String, Object?>{'languageCode': 'ar', 'baseUrl': 'https://t?ar', 'name': <String, Object?>{'simpleText': 'العربية'}},
      <String, Object?>{'languageCode': 'en', 'baseUrl': 'https://t?en', 'name': <String, Object?>{'simpleText': 'English'}},
      <String, Object?>{'languageCode': 'fr', 'baseUrl': 'https://t?fr', 'name': <String, Object?>{'simpleText': 'Français'}},
    ]));
    expect(usableSubtitleTracks(player!.subtitles).length, 3);
  });

  test('تركة من غير رابط لسه بتتعرض (التنزيل بيمشي من المحرك)', () {
    final player = InnerTube.parsePlayer(_player(tracks: <Map<String, Object?>>[
      <String, Object?>{'languageCode': 'ar', 'name': <String, Object?>{'simpleText': 'العربية'}},
    ]));
    expect(player!.subtitles.length, 1);
    expect(player.subtitles.first.url, isNull);
  });

  test('تركة من غير كود بتتشال، والرد من غير captionTracks مابيكسرش', () {
    final player = InnerTube.parsePlayer(_player(tracks: <Map<String, Object?>>[
      <String, Object?>{'baseUrl': 'https://t', 'name': <String, Object?>{'simpleText': 'بدون كود'}},
    ]));
    expect(player!.subtitles, isEmpty);
    final empty = InnerTube.parsePlayer(jsonEncode(<String, Object?>{
      'videoDetails': <String, Object?>{'title': 'فيديو'},
    }));
    expect(empty, isNotNull);
    expect(empty!.subtitles, isEmpty);
  });

  test('لغات الترجمة بتتقرا من الرد، والنسخ المترجمة بتتبني منها', () {
    final player = InnerTube.parsePlayer(_player(
      tracks: <Map<String, Object?>>[
        <String, Object?>{
          'languageCode': 'en',
          'baseUrl': 'https://t?en',
          'isTranslatable': true,
          'name': <String, Object?>{'simpleText': 'English'},
        },
      ],
      translations: <Map<String, Object?>>[
        <String, Object?>{'languageCode': 'ar', 'languageName': <String, Object?>{'simpleText': 'العربية'}},
        <String, Object?>{'languageCode': 'fr', 'languageName': <String, Object?>{'simpleText': 'Français'}},
      ],
    ));
    expect(player!.translationLanguages.length, 2);
    final translated = translatedTracks(player.subtitles.first, player.translationLanguages);
    expect(translated.length, 2);
    expect(translated.map((t) => t.translateTo).toSet(), <String>{'ar', 'fr'});
    expect(translated.first.label.contains('مترجمة'), isTrue);
    // اللغة الأصلية نفسها مابتتكررش كترجمة.
    final same = translatedTracks(
      player.subtitles.first,
      <String, String>{'en': 'English', 'ar': 'العربية'},
    );
    expect(same.map((t) => t.translateTo), isNot(contains('en')));
  });

  test('تركة مش قابلة للترجمة مابتولّدش نسخ مترجمة', () {
    const base = SubtitleTrack(code: 'en', name: 'English');
    expect(translatedTracks(base, <String, String>{'ar': 'العربية'}), isEmpty);
  });
}

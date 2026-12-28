import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';

/// ترجمات مصدر مش يوتيوب (فيسبوك): بتيجي في نفس استخراج الفيديو، وبتوصل
/// للواجهة بنفس شكل ترجمات يوتيوب — والفرق إن «مفيش ترجمة» فيها إجابة
/// نهائية، مش «لسه بندوّر».
void main() {
  test('قايمة ترجمات فيسبوك بتتحوّل لتراكات بنفس الشكل', () {
    final tracks = subtitleTracksFromPayload(<Map<String, dynamic>>[
      <String, dynamic>{'code': 'ar_AR', 'name': 'العربية', 'auto': false, 'url': null},
      <String, dynamic>{'code': 'en_US', 'name': 'English', 'auto': true, 'url': 'https://x/y'},
    ]);
    expect(tracks, isNotNull);
    expect(tracks!.length, 2);
    expect(tracks.first.code, 'ar_AR');
    expect(tracks.first.name, 'العربية');
    expect(tracks.first.auto, isFalse);
    expect(tracks.last.auto, isTrue);
  });

  test('حدث ترجمات فاضي من مصدر مش يوتيوب بيعتبر إجابة نهائية', () {
    const media = MediaInfo(
      title: 'فيديو فيسبوك',
      uploader: 'صفحة',
      source: 'facebook',
      durationSeconds: 60,
      captionsChecked: false,
    );
    final merged = mergeCaptionsEvent(media, const <SubtitleTrack>[], checked: true);
    expect(merged.subtitles, isEmpty);
    expect(merged.captionsChecked, isTrue);
    expect(
      subtitleNoneText(
        source: merged.source,
        captionsChecked: merged.captionsChecked,
        timedOut: false,
        problem: false,
      ),
      'مفيش ترجمة متاحة للفيديو ده.',
    );
  });

  facebookPayloadCases();

  test('ترجمات فيسبوك موجودة: بتظهر وبتتحفظ مع الفيديو', () {
    const media = MediaInfo(
      title: 'فيديو فيسبوك',
      uploader: 'صفحة',
      source: 'facebook',
      durationSeconds: 60,
      captionsChecked: false,
    );
    const track = SubtitleTrack(code: 'ar_AR', name: 'العربية', auto: false);
    final merged = mergeCaptionsEvent(media, const <SubtitleTrack>[track], checked: true);
    expect(merged.subtitles.length, 1);
    expect(merged.subtitles.first.code, 'ar_AR');
    expect(merged.captionsChecked, isTrue);
  });
}

// حالات بيانات حقيقية الشكل من المحرك لفيسبوك: نفس اللغة بأكواد إقليمية،
// وتركات من غير اسم، وقايمة فاضية.
void facebookPayloadCases() {
  test('نفس اللغة بأكواد إقليمية بتتوحّد في صف واحد', () {
    final tracks = subtitleTracksFromPayload(<Map<String, dynamic>>[
      <String, dynamic>{'code': 'ar_AR', 'name': 'العربية', 'auto': false, 'url': null},
      <String, dynamic>{'code': 'ar', 'name': 'العربية', 'auto': true, 'url': null},
      <String, dynamic>{'code': 'en_US', 'name': 'English', 'auto': false, 'url': null},
    ])!;
    final usable = usableSubtitleTracks(tracks);
    expect(usable.map((t) => t.code.split(RegExp(r'[-_]')).first).toSet().length, 2);
    // المرفوعة بتغلب التلقائية لنفس اللغة.
    expect(usable.firstWhere((t) => t.code.startsWith('ar')).auto, isFalse);
  });

  test('تركة من غير اسم بتتعرض بكودها، ومن غير رابط لسه صالحة للتنزيل', () {
    final tracks = subtitleTracksFromPayload(<Map<String, dynamic>>[
      <String, dynamic>{'code': 'fr_FR', 'auto': false, 'url': null},
    ])!;
    expect(tracks.single.code, 'fr_FR');
    expect(tracks.single.name, isNotEmpty);
    expect(tracks.single.url, isNull);
  });

  test('قايمة فاضية أو مش ليستة = مفيش تراكات مش استثناء', () {
    expect(subtitleTracksFromPayload(const <Map<String, dynamic>>[]), isEmpty);
    expect(subtitleTracksFromPayload(null), isNull);
    expect(subtitleTracksFromPayload('garbage'), isNull);
  });
}

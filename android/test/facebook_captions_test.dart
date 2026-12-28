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

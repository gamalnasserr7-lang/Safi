import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// جملة «مفيش ترجمة» بتفرّق بين مصدر يوتيوب ومصدر تاني.
void main() {
  test('مصدر مش يوتيوب: مفيش ترجمة متاحة', () {
    expect(
      subtitleNoneText(source: 'facebook', captionsChecked: false, timedOut: true, problem: false),
      'مفيش ترجمة متاحة للفيديو ده.',
    );
    expect(
      subtitleNoneText(source: 'facebook', captionsChecked: true, timedOut: false, problem: false),
      'مفيش ترجمة متاحة للفيديو ده.',
    );
  });

  test('يوتيوب لسه ماردّش: جرّب تاني', () {
    expect(
      subtitleNoneText(source: 'youtube', captionsChecked: false, timedOut: true, problem: false),
      contains('ماعرفتش أجيب ترجمة'),
    );
    expect(
      subtitleNoneText(source: 'youtube', captionsChecked: false, timedOut: false, problem: true),
      contains('ماعرفتش أجيب ترجمة'),
    );
  });

  test('يوتيوب لسه بيدوّر: مفيش حكم لسه', () {
    expect(
      subtitleNoneText(source: 'youtube', captionsChecked: false, timedOut: false, problem: false),
      'بندوّر على ترجمة…',
    );
  });

  test('يوتيوب رد وقال مفيش: مفيش ترجمة', () {
    expect(
      subtitleNoneText(source: 'youtube', captionsChecked: true, timedOut: true, problem: false),
      'مفيش ترجمة في الفيديو ده.',
    );
  });
}

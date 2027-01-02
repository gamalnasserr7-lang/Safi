import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

/// جملة فشل الترجمة بتتحدد بالمصدر: يوتيوب ليه جملته، والمصادر التانية
/// ليها جملة محايدة، ومعاها زرار «جرّب تاني» في الشاشة.
void main() {
  test('يوتيوب: رد مش 200 ليه جملته', () {
    expect(
      subtitleFailureText(isYouTube: true, emptyReply: false),
      'يوتيوب مارجّعش الترجمة دي. جرّب ترجمة تانية.',
    );
  });

  test('يوتيوب: رد فاضي ليه جملة تانية', () {
    expect(
      subtitleFailureText(isYouTube: true, emptyReply: true),
      'الترجمة دي جت فاضية. جرّب ترجمة تانية.',
    );
  });

  test('مصدر مش يوتيوب: جملة محايدة في الحالتين', () {
    expect(subtitleFailureText(isYouTube: false, emptyReply: false), subtitleFetchFailedMessage);
    expect(subtitleFailureText(isYouTube: false, emptyReply: true), subtitleFetchFailedMessage);
    expect(subtitleFetchFailedMessage, 'مش قادر أجيب ملف الترجمة ده.');
  });

  test('الجملة المحايدة مابتذكرش يوتيوب', () {
    expect(subtitleFetchFailedMessage.contains('يوتيوب'), isFalse);
  });
}

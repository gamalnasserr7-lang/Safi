import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';
import 'package:safi_app/models/models.dart';

/// الشيت لازم يفتح على أول تحديث حتى لو الصفوف جاية من InnerTube،
/// والصفوف دي لازم تكون قابلة للعرض.
void main() {
  const body = '{"videoDetails":{"title":"فيديو"},'
      '"streamingData":{"adaptiveFormats":['
      '{"itag":137,"url":"https://v.example/1080","mimeType":"video/mp4","height":1080},'
      '{"itag":136,"url":"https://v.example/720","mimeType":"video/mp4","height":720},'
      '{"itag":140,"url":"https://a.example/a","mimeType":"audio/mp4"}'
      ']}}';

  test('التحديث المبكّر فيه صفوف: يعني الشيت عنده حاجة يعرضها', () {
    final player = InnerTube.parsePlayer(body)!;
    expect(player.fastFormats, isNotEmpty);
    expect(player.fastFormats.where((f) => f.kind == FormatKind.video).length, 2);
    // الصفوف موجودة (الشيت عنده حاجة يعرضها)، بس مفيش ستريم فيديو-بس
    // يتسلّم للمشغّل: ده اللي كان بيعلّق ١٥ ثانية على جهازه.
    expect(player.streamKind, isNot('videoOnly'));
  });

  test('كل صف ليه رابط، ومفيش formatId (مشاهدة بس)', () {
    for (final row in InnerTube.parsePlayer(body)!.fastFormats) {
      expect(row.playUrl, isNotNull);
      expect(row.formatId, isNull);
    }
  });
}

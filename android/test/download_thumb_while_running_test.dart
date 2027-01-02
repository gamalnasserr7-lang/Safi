import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/youtube_links.dart';
import 'package:safi_app/widgets/download_row.dart';

/// «وتظهر صورة الفيديو وهو بيحمل»: الصف كان بيوري الصورة بعد ما تتحفظ على
/// الجهاز بس، وقبل كده أيقونة رمادية. الصورة بقت تظهر من معرّف الفيديو
/// من أول لحظة، من غير أي طلب زيادة للشيت.
DownloadItem _item({
  required DownloadPhase phase,
  String? videoId,
  String? thumbnailUrl,
}) =>
    DownloadItem(
      id: 'job-1',
      title: 'طريقة عمل القهوة',
      label: '360p · MP4',
      phase: phase,
      url: 'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
      videoId: videoId,
      thumbnailUrl: thumbnailUrl,
    );

Widget _host(Widget child) => MaterialApp(
      home: Scaffold(body: ListView(children: <Widget>[child])),
    );

void main() {
  test('رابط الصورة من المعرّف', () {
    expect(
      youtubeThumbUrl('nq6kaMYdJhQ'),
      'https://i.ytimg.com/vi/nq6kaMYdJhQ/hqdefault.jpg',
    );
    expect(youtubeThumbUrl(''), '');
    expect(youtubeThumbUrl(null), '');
    expect(youtubeThumbUrl('مش-معرّف'), '');
  });

  testWidgets('صف بينزّل بيوري صورة الفيديو', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, videoId: 'nq6kaMYdJhQ'),
    )));
    await tester.pump();

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, isNotEmpty);
    final provider = images.first.image;
    expect(provider, isA<NetworkImage>());
    expect(
      (provider as NetworkImage).url,
      'https://i.ytimg.com/vi/nq6kaMYdJhQ/hqdefault.jpg',
    );
  });

  testWidgets('الرابط المحفوظ مع العنصر بيغلب المعرّف', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(
        phase: DownloadPhase.running,
        videoId: 'nq6kaMYdJhQ',
        thumbnailUrl: 'https://example.com/thumb.jpg',
      ),
    )));
    await tester.pump();

    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images, isNotEmpty);
    expect(
      ((images.first.image) as NetworkImage).url,
      'https://example.com/thumb.jpg',
    );
  });

  testWidgets('على ٣٦٠dp الصورة مابتزقّش الصف ومابتقصّش العنوان', (tester) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, videoId: 'nq6kaMYdJhQ'),
    )));
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsWidgets);
  });
}

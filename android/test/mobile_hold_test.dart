import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

DownloadItem _held() => DownloadItem(
      id: 'h1',
      title: 'فيديو',
      label: '1080p · MP4',
      phase: DownloadPhase.queued,
    )..waitingNetwork = true;

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: ListView(children: <Widget>[child])),
      ),
    );

void main() {
  testWidgets('صف ممسوك: بيقول «في انتظار Wi-Fi» وفيه زرار تجاوز', (tester) async {
    var overridden = 0;
    await tester.pumpWidget(_host(DownloadRow(
      item: _held(),
      onOverrideNetwork: () => overridden++,
    )));
    expect(find.textContaining('في انتظار Wi-Fi'), findsOneWidget);
    await tester.tap(find.text('نزّل دلوقتي'));
    await tester.pump();
    expect(overridden, 1);
  });

  testWidgets('من غير تجاوز: السطر بيقول «مستني الشبكة…» ومفيش زرار', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _held())));
    expect(find.textContaining('مستني الشبكة'), findsOneWidget);
    expect(find.text('نزّل دلوقتي'), findsNothing);
  });

  testWidgets('صف شغّال: مفيش زرار تجاوز', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: DownloadItem(
        id: 'r1',
        title: 'فيديو',
        label: '1080p · MP4',
        phase: DownloadPhase.running,
      )..waitingNetwork = true,
      onOverrideNetwork: () {},
    )));
    expect(find.text('نزّل دلوقتي'), findsNothing);
  });
}

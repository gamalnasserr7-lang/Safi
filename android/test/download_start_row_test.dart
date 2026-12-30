import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

DownloadItem _item({
  required DownloadPhase phase,
  bool starting = false,
  double percent = 0,
  String? message,
}) {
  return DownloadItem(
    id: 'dl_1',
    title: 'درس المونتاج من الصفر',
    label: '720p · MP4',
    phase: phase,
    percent: percent,
    message: message,
    friendlyMessage: message != null,
    url: 'https://youtu.be/a',
  )..starting = starting;
}

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: ListView(children: [child])),
      ),
    );

void main() {
  testWidgets('صف بدأ من الطابور ولسه مفيش تقدّم: بيقول بيبدأ مش بينزل', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _item(phase: DownloadPhase.running, starting: true))));
    await tester.pump();
    expect(find.text('بيبدأ'), findsOneWidget);
    expect(find.text('بينزل'), findsNothing);
    expect(find.text('بنجهّز التنزيل…'), findsOneWidget);
  });

  testWidgets('أول تقدّم حقيقي: الحالة بتبقى بينزل', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, percent: 12, starting: false),
    )));
    await tester.pump();
    expect(find.text('بينزل'), findsOneWidget);
    expect(find.text('بيبدأ'), findsNothing);
  });

  testWidgets('صف خلص والحرق ماحصلش: السطر بيبان على الصف', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(
        phase: DownloadPhase.done,
        percent: 100,
        message: 'الحرق ماحصلش: الفيديو نزل بملف ترجمة جنبه، ومش هيبان في معرض الصور.',
      ),
    )));
    await tester.pump();
    expect(
      find.text('الحرق ماحصلش: الفيديو نزل بملف ترجمة جنبه، ومش هيبان في معرض الصور.'),
      findsOneWidget,
    );
  });
}

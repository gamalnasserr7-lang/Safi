import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

DownloadItem _item({
  required DownloadPhase phase,
  bool starting = false,
  double percent = 0,
  String? message,
  int? ackMs,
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
  )..starting = starting
   ..ackMs = ackMs;
}

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: ListView(children: [child])),
      ),
    );

void main() {
  testWidgets('صف بدأ والمحرك لسه ماردّش: بيقول بيجهّز الملف مش 0%', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(item: _item(phase: DownloadPhase.running, starting: true))));
    await tester.pump();
    expect(find.text('بيجهّز'), findsOneWidget);
    expect(find.text('بينزل'), findsNothing);
    expect(find.text('بنجهّز الملف…'), findsOneWidget);
    // نسبة 0% لوحدها مش معلومة: مابتظهرش والصف لسه بيجهّز.
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('المحرك رد ولسه مفيش بايت: الصف بيقول بيبدأ التحميل', (tester) async {
    // مفيش مرحلة اسمها «بنستخرج الرابط» في التنزيلات: المستخدم طلب إن
    // التحميل يبدأ على طول، والاستخراج شغل داخلي.
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, starting: true, ackMs: 4200),
    )));
    await tester.pump();
    expect(find.text('بيبدأ التحميل…'), findsOneWidget);
    expect(find.textContaining('استخرج'), findsNothing);
    expect(find.text('0%'), findsNothing);
  });

  testWidgets('نسبة بدأت والسرعة لسه: بيبدأ التحميل بدل سطر فاضي', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, percent: 3, starting: false),
    )));
    await tester.pump();
    expect(find.text('بيبدأ التحميل…'), findsOneWidget);
  });

  testWidgets('أول تقدّم حقيقي: الحالة بتبقى بينزل', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(phase: DownloadPhase.running, percent: 12, starting: false),
    )));
    await tester.pump();
    expect(find.text('بينزل'), findsOneWidget);
    expect(find.text('بيبدأ'), findsNothing);
  });

  testWidgets('صف خلص والترجمة مادخلتش الفيديو: السطر بيبان على الصف', (tester) async {
    await tester.pumpWidget(_host(DownloadRow(
      item: _item(
        phase: DownloadPhase.done,
        percent: 100,
        message: 'الترجمة مادخلتش في الفيديو: نزل بملف ترجمة جنبه، ومش هتبان في معرض الصور.',
      ),
    )));
    await tester.pump();
    expect(
      find.text('الترجمة مادخلتش في الفيديو: نزل بملف ترجمة جنبه، ومش هتبان في معرض الصور.'),
      findsOneWidget,
    );
  });
}

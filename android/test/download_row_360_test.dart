import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/download_progress.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

/// صف شغّال بكل الأرقام: النسبة والسرعة والوقت والمرحلة.
DownloadItem _running() {
  return DownloadItem(
    id: 'dl_360',
    title: 'درس المونتاج من الصفر — الحلقة الطويلة',
    label: '1080p · MP4',
    phase: DownloadPhase.running,
    percent: 47.4,
    url: 'https://youtu.be/a',
  )
    ..speedBytesPerSecond = 4823000
    ..etaSeconds = 185
    ..downloadedBytes = 41 * 1024 * 1024;
}

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: MediaQuery(
        // ٣٦٠dp عرض، وخط أكبر ١.٣ مرة: أضيق حالة حقيقية على تليفون صغير.
        data: const MediaQueryData(
          size: Size(360, 740),
          textScaler: TextScaler.linear(1.3),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: ListView(children: <Widget>[child])),
        ),
      ),
    );

Future<void> _pumpAt360(WidgetTester tester, DownloadItem item) async {
  tester.view.physicalSize = const Size(360, 740);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(_host(DownloadRow(item: item)));
  await tester.pump();
}

void main() {
  testWidgets('على ٣٦٠dp بخط ١.٣: النسبة والسرعة وسطر الحالة بلا قص', (tester) async {
    await _pumpAt360(tester, _running());

    // مفيش تجاوز في التخطيط.
    expect(tester.takeException(), isNull);

    // النسبة ظاهرة كاملة.
    expect(find.text('47%'), findsOneWidget);

    // سطر الحالة: مش مقصوص، وفيه السرعة والوقت.
    final status = tester.renderObject<RenderParagraph>(
      find.byKey(const ValueKey<String>('row-status')),
    );
    expect(
      status.didExceedMaxLines,
      isFalse,
      reason: 'سطر الحالة اتقص: "${status.text.toPlainText()}"',
    );
    expect(status.text.toPlainText(), contains('م.ب/ث'));
  });

}

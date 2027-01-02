import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/bulk_download_screen.dart';
import 'package:safi_app/services/bulk_download.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/subtitle_controls.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: ListView(children: <Widget>[child])),
      ),
    );

Widget _controls({
  bool enabled = true,
  bool expanded = false,
  bool burn = true,
  bool transcript = true,
  SubtitleTrack language = bulkArabicSubtitle,
  ValueChanged<bool>? onEnabled,
  ValueChanged<SubtitleTrack>? onLanguage,
  ValueChanged<bool>? onExpanded,
  ValueChanged<bool>? onBurn,
  ValueChanged<bool>? onTranscript,
}) => SubtitleControls(
      enabled: enabled,
      language: language,
      languages: bulkSubtitleLanguages,
      expanded: expanded,
      burn: burn,
      transcript: transcript,
      onEnabled: onEnabled ?? (_) {},
      onLanguage: onLanguage ?? (_) {},
      onExpanded: onExpanded ?? (_) {},
      onBurn: onBurn ?? (_) {},
      onTranscript: onTranscript ?? (_) {},
    );

void main() {
  testWidgets('مقفول افتراضيًا: مفيش لغات ولا مفاتيح، والملخص بيقول الحالة',
      (tester) async {
    await tester.pumpWidget(_host(_controls()));
    expect(find.byKey(const ValueKey<String>('subtitle-lang-ar')), findsNothing);
    expect(find.byKey(const ValueKey<String>('subtitle-burn')), findsNothing);
    expect(find.textContaining('العربية'), findsOneWidget);
  });

  testWidgets('الفتح بيوري اللغتين والمفتاحين', (tester) async {
    await tester.pumpWidget(_host(_controls(expanded: true)));
    expect(find.byKey(const ValueKey<String>('subtitle-lang-ar')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtitle-lang-en')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtitle-burn')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('subtitle-transcript')),
      findsOneWidget,
    );
  });

  testWidgets('كل مفتاح بيمشي خط إنتاجه لوحده', (tester) async {
    final burns = <bool>[];
    final transcripts = <bool>[];
    await tester.pumpWidget(_host(_controls(
      expanded: true,
      onBurn: burns.add,
      onTranscript: transcripts.add,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-burn')));
    await tester.pump();
    // الإظهار مقفول ومفيش أي أثر على ملف النص.
    expect(burns, <bool>[false]);
    expect(transcripts, isEmpty);

    await tester.tap(find.byKey(const ValueKey<String>('subtitle-transcript')));
    await tester.pump();
    expect(transcripts, <bool>[false]);
    expect(burns, <bool>[false]);
  });

  testWidgets('اللغة بتتغير من الشيب', (tester) async {
    SubtitleTrack? picked;
    await tester.pumpWidget(_host(_controls(
      expanded: true,
      onLanguage: (track) => picked = track,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-lang-en')));
    await tester.pump();
    expect(picked?.code, 'en');
  });

  testWidgets('السهم بيقفل التفاصيل', (tester) async {
    final expanded = <bool>[];
    await tester.pumpWidget(_host(_controls(
      expanded: true,
      onExpanded: expanded.add,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-header')));
    await tester.pump();
    expect(expanded, <bool>[false]);
  });

  testWidgets('الترجمة مقفولة: المفاتيح مقفولة ومابتتلمسش', (tester) async {
    var burns = 0;
    await tester.pumpWidget(_host(_controls(
      enabled: false,
      expanded: true,
      onBurn: (_) => burns++,
    )));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-burn')));
    await tester.pump();
    expect(burns, 0);
  });

  testWidgets('صفحة الدفعة: English بيوصل للطلب، والتفاصيل بتفتح لوحدها',
      (tester) async {
    BulkStart? start;
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  start = await Navigator.of(context).push<BulkStart>(
                    MaterialPageRoute<BulkStart>(
                      builder: (_) => const BulkDownloadScreen(
                        items: <PlaylistItem>[
                          PlaylistItem(
                            id: 'a',
                            title: 'فيديو',
                            url: 'https://youtu.be/a',
                          ),
                        ],
                      ),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    // الترجمة مقفولة: مفيش اختيار لغة ظاهر.
    expect(find.byKey(const ValueKey<String>('bulk-subtitle-header')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtitle-lang-en')), findsNothing);

    // تشغيل الترجمة بيفتح التفاصيل، وEnglish بيتختار.
    await tester.tap(find.byKey(const ValueKey<String>('bulk-subtitle')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-lang-en')));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('bulk-start')));
    await tester.pumpAndSettle();
    expect(start!.subtitle?.code, 'en');
    expect(start!.burn, isTrue);
    expect(start!.transcript, isTrue);
  });
}

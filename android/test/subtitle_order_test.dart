import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/widgets/subtitle_language_list.dart';

/// ترتيب لغات الترجمة: العربي الأول، بعده الإنجليزي، والباقي ورا «المزيد».
void main() {
  // playable بيتبني من وجود الرابط، فبنحط رابط وهمي: التركة اللي مالها
  // رابط بتتشال من قايمة الاختيار أصلًا.
  SubtitleTrack track(String code, {String? translateTo}) => SubtitleTrack(
        code: code,
        name: code,
        auto: false,
        url: 'https://example.invalid/$code.vtt',
        translateTo: translateTo,
      );

  test('الترتيب: عربي ثم إنجليزي ثم الباقي', () {
    final ordered = orderedSubtitleTracks(<SubtitleTrack>[
      track('de'),
      track('en'),
      track('es'),
      track('ar'),
      track('fr'),
    ]);
    expect(ordered.map((t) => t.code).toList(),
        <String>['ar', 'en', 'de', 'es', 'fr']);
  });

  test('العربي المترجم بيتحسب عربي', () {
    final ordered = orderedSubtitleTracks(<SubtitleTrack>[
      track('en'),
      track('de', translateTo: 'ar'),
    ]);
    expect(ordered.first.id, 'de>ar');
  });

  test('الأساسي: عربي وإنجليزي وبس', () {
    final basic = basicSubtitleTracks(<SubtitleTrack>[
      track('de'),
      track('ar'),
      track('fr'),
      track('en'),
    ]);
    expect(basic.map((t) => t.code).toList(), <String>['ar', 'en']);
  });

  test('مفيش عربي ولا إنجليزي: أول لغتين', () {
    final basic = basicSubtitleTracks(<SubtitleTrack>[
      track('de'),
      track('fr'),
      track('es'),
    ]);
    expect(basic.map((t) => t.code).toList(), <String>['de', 'fr']);
  });

  testWidgets('«المزيد» بيفتح الباقي في نفس المكان', (tester) async {
    final tracks = <SubtitleTrack>[
      track('de'),
      track('en'),
      track('fr'),
      track('ar'),
      track('es'),
    ];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SubtitleLanguageList(
            tracks: tracks,
            rowBuilder: (context, value) => Text('lang:${value.code}'),
            moreRowBuilder: (context, expanded, onTap) => TextButton(
              onPressed: onTap,
              child: Text(expanded ? 'أقل' : 'المزيد'),
            ),
          ),
        ),
      ),
    );
    // المقفول: العربي والإنجليزي بس، ومفيش لغات تانية ظاهرة.
    expect(find.text('lang:ar'), findsOneWidget);
    expect(find.text('lang:en'), findsOneWidget);
    expect(find.text('lang:de'), findsNothing);
    expect(find.text('lang:fr'), findsNothing);
    expect(find.text('المزيد'), findsOneWidget);

    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    // المفتوح: الباقي ظهر، والعربي والإنجليزي لسه في الأول ومش مكررين.
    expect(find.text('lang:de'), findsOneWidget);
    expect(find.text('lang:fr'), findsOneWidget);
    expect(find.text('lang:es'), findsOneWidget);
    expect(find.text('lang:ar'), findsOneWidget);
    expect(find.text('lang:en'), findsOneWidget);
    expect(find.text('أقل'), findsOneWidget);
  });

  testWidgets('فيديو بلغتين بس: مفيش «المزيد»', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SubtitleLanguageList(
            tracks: <SubtitleTrack>[track('en'), track('ar')],
            rowBuilder: (context, value) => Text('lang:${value.code}'),
            moreRowBuilder: (context, expanded, onTap) => TextButton(
              onPressed: onTap,
              child: const Text('المزيد'),
            ),
          ),
        ),
      ),
    );
    expect(find.text('lang:ar'), findsOneWidget);
    expect(find.text('lang:en'), findsOneWidget);
    expect(find.text('المزيد'), findsNothing);
  });
}

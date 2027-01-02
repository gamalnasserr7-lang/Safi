import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/transcript_api.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// الشيت فيه صف «عاوز الفيديو مترجم؟» مقفول افتراضيًا. لما يتفتح: لو
/// الترجمات لسه مش معروفة بيظهر بلوك مموّه في نص الشاشة، ولما الإجابة توصل
/// بيقفل لوحده وبتبان اللغات اللي الفيديو عنده فعلًا.
MediaInfo _media(
  List<SubtitleTrack> tracks, {
  bool checked = true,
  String source = 'youtube',
}) =>
    MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: source,
      durationSeconds: 120,
      formats: const <FormatOption>[
        FormatOption(id: '22', label: '720p', sub: 'MP4', kind: FormatKind.video, height: 720, formatId: '22'),
      ],
      subtitles: tracks,
      captionsChecked: checked,
    );

Future<void> _openSheet(
  WidgetTester tester,
  MediaInfo media, {
  ValueNotifier<MediaInfo?>? notifier,
  String? videoUrl,
  TranscriptApi? transcriptApi,
}) async {
  // شاشة طويلة: الشيت كله ظاهر في الاختبار من غير سكرول، والخط في الاختبار
  // مش خط التطبيق فالصفوف أطول.
  tester.view.physicalSize = const Size(390, 1700);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          body: Builder(
            builder: (context) => Center(
              child: ElevatedButton(
                onPressed: () => showFormatSheet(
                  context: context,
                  media: media,
                  folder: 'Safi',
                  folders: SaveFolders.fallback,
                  mediaNotifier: notifier,
                  videoUrl: videoUrl,
                  transcriptApi: transcriptApi,
                  onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
                ),
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('افتح'));
  await tester.pumpAndSettle();
  // الشيت بقى بيوري الكروت التلاتة الأول، وصفوف الفيديو (ومفتاح الترجمة)
  // مبتتبنيش غير لما يتختار وضع الفيديو.
  await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
  await tester.pumpAndSettle();
}

/// بيفتح مفتاح الترجمة في صف الشيت (مفيش سؤال ولا زرار «تمام»).
Future<void> _answer(WidgetTester tester, {bool settle = true}) async {
  await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
  if (settle) {
    await tester.pumpAndSettle();
  } else {
    // بلوك الانتظار بيلف على طول، وpumpAndSettle بيمشي بالوقت لحد ما مهلة
    // الانتظار (٢٥ ثانية) تخلص — فبنقدم إطار واحد بس.
    await tester.pump(const Duration(milliseconds: 300));
  }
}

Future<void> _close(WidgetTester tester) async {
  await tester.tap(find.byIcon(Icons.close_rounded));
  await tester.pumpAndSettle();
}


/// العلامة «تلقائية» بقت عنصر منفصل جنب الاسم في نفس الصف، مش سلسلة واحدة
/// («العربية · تلقائي»). المدقق ده بيجمع نصوص الصف اللي المستخدم شايفها
/// ويقارنها بالجملة المتوقعة، فالتستات تفضل بتتكلم عن اللي على الشاشة.
Finder trackLabel(String expected) => find.byElementPredicate((Element element) {
      if (element.widget is! Row) return false;
      final parts = <String>[];
      var nestedRow = false;
      void walk(Element child) {
        final widget = child.widget;
        // الصف الداخلي بس: صف القايمة اللي حواليه بيلمّ نفس النصوص.
        if (widget is Row) nestedRow = true;
        if (widget is Text && widget.data != null) parts.add(widget.data!);
        child.visitChildren(walk);
      }

      element.visitChildren(walk);
      return !nestedRow && parts.join(' ') == expected;
    });

void main() {
  testWidgets('فيديو مش يوتيوب: جملة «مفيش ترجمة متاحة»، مش «جرّب تاني»', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[], checked: false, source: 'facebook'),
    );
    await _answer(tester, settle: false);
    // بعد مهلة الانتظار كمان: نفس الجملة.
    await tester.pump(const Duration(seconds: 26));

    expect(find.text('مفيش ترجمة متاحة للفيديو ده.'), findsOneWidget);
    expect(find.textContaining('ماعرفتش أجيب ترجمة'), findsNothing);
  });

  testWidgets('يوتيوب لسه ماردّش: جملة «جرّب تاني» زي ما هي', (tester) async {
    await _openSheet(tester, _media(const <SubtitleTrack>[], checked: false));
    await _answer(tester, settle: false);
    await tester.pump(const Duration(seconds: 26));

    expect(find.textContaining('ماعرفتش أجيب ترجمة'), findsOneWidget);
    expect(find.text('مفيش ترجمة متاحة للفيديو ده.'), findsNothing);
  });

  testWidgets('الصف موجود ومقفول افتراضيًا، ومفيش لغات قبل ما يفتحه', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://example.com/en.vtt'),
      ]),
    );

    expect(find.text('عاوز الفيديو مترجم؟'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtitle-switch')), findsOneWidget);
    // ولا لغة ظاهرة قبل ما يفتح المفتاح.
    expect(find.text('العربية'), findsNothing);
    expect(find.text('الإنجليزية'), findsNothing);

    // يفتحه ويرجع يقفله: مفيش أي حاجة عن الترجمة بتفضل في الشيت.
    await _answer(tester);
    expect(find.text('العربية'), findsOneWidget);
    await _answer(tester);
    expect(find.text('العربية'), findsNothing);
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
    // الصف نفسه بيفضل موجود، مقفول.
    expect(find.text('عاوز الفيديو مترجم؟'), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('subtitle-switch')), findsOneWidget);
  });

  testWidgets('لما يشغّله: بتظهر لغات الفيديو الحقيقية بس', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://example.com/en.vtt'),
      ]),
    );
    await _answer(tester);

    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(find.textContaining('تلقائي'), findsNothing);
    // لغة مش موجودة في الفيديو ماتظهرش.
    expect(find.text('الفرنسية'), findsNothing);
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
  });

  testWidgets('فيديو بترجمة تلقائية بس: بتظهر ومعلّمة تلقائي', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar.json3'),
      ]),
    );
    await _answer(tester);

    expect(trackLabel('العربية · تلقائية'), findsOneWidget);
    // الاسم بقى جوّه صف العلامة، مش صف لوحده: بيظهر مرة واحدة.
    expect(find.text('العربية'), findsOneWidget);
  });

  testWidgets('نفس اللغة مرفوعة ومتلقائية: المرفوعة بس', (tester) async {
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar.json3'),
        SubtitleTrack(code: 'en', name: 'English', auto: true, url: 'https://example.com/en.json3'),
      ]),
    );
    await _answer(tester);

    expect(find.text('العربية'), findsOneWidget);
    expect(trackLabel('العربية · تلقائية'), findsNothing);
    expect(trackLabel('الإنجليزية · تلقائية'), findsOneWidget);
  });

  testWidgets('لغة من غير لينك مباشر بتتعرض برضه، واللي ليها لينك الأول', (tester) async {
    // **تغيير مقصود:** القاعدة القديمة كانت بتشيل التركة اللي مالهاش لينك
    // من القايمة. المستخدم شاف النتيجة: فيديو عنده ١١ لغة عرض لغة واحدة،
    // لأن تراكات المحرك مابيكونش معاها رابط. المحرك بينزّل اللغة بكودها
    // (--sub-langs)، فاللغة قابلة للتنزيل وصفها مش ميت.
    await _openSheet(
      tester,
      _media(const <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true),
        SubtitleTrack(code: 'en', name: 'English', auto: true, url: ''),
        SubtitleTrack(code: 'fr', name: 'French', url: 'https://example.com/fr.vtt'),
      ]),
    );
    await _answer(tester);

    // العربي والإنجليزي ظاهرين، والفرنسي ورا «المزيد» زي كل لغة تالتة.
    expect(find.text('العربية'), findsOneWidget);
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(find.text('الفرنسية'), findsNothing);
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
    // والفرنسي موجود في القايمة الكاملة، مش ضايع.
    final media = _media(const <SubtitleTrack>[
      SubtitleTrack(code: 'ar', name: 'Arabic', auto: true),
      SubtitleTrack(code: 'en', name: 'English', auto: true, url: ''),
      SubtitleTrack(code: 'fr', name: 'French', url: 'https://example.com/fr.vtt'),
    ]);
    expect(
      extraSubtitleTracks(media.subtitles).map((t) => t.code),
      <String>['fr'],
    );
  });

  testWidgets('فيديو من غير ترجمة أصلًا: بيقول كده بصراحة ومفيش لغات', (tester) async {
    await _openSheet(tester, _media(const <SubtitleTrack>[]));
    await _answer(tester);

    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsOneWidget);
    expect(find.text('تلقائية'), findsNothing);
  });

  testWidgets('لسه بيدوّر: سطر جوّه الشيت، وبعد المهلة بيقول الحقيقة', (tester) async {
    await _openSheet(tester, _media(const <SubtitleTrack>[], checked: false));
    await _answer(tester, settle: false);

    // سطر جوّه الشيت مش ستارة على الشاشة، وفيه علامة إلغاء (X).
    expect(find.text('بندوّر على ترجمة…'), findsOneWidget);
    expect(find.byIcon(Icons.close), findsOneWidget);
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
    expect(find.text('ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.'), findsNothing);

    // وبعد المهلة البلوك بيقفل والشيت بيقول الحقيقة بدل ما يفضل بيدور للأبد.
    await tester.pump(const Duration(seconds: 26));
    await tester.pumpAndSettle();
    expect(find.text('بندوّر على ترجمة…'), findsNothing);
    expect(find.text('ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.'), findsOneWidget);
    await _close(tester);
  });

  testWidgets('اللغات اللي بتوصل متأخرة بتظهر والشيت مفتوح', (tester) async {
    final notifier = ValueNotifier<MediaInfo?>(_media(const <SubtitleTrack>[], checked: false));
    await _openSheet(tester, notifier.value!, notifier: notifier);
    await _answer(tester, settle: false);
    expect(find.text('بندوّر على ترجمة…'), findsOneWidget);

    notifier.value = _media(const <SubtitleTrack>[
      SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar.json3'),
    ]);
    await tester.pumpAndSettle();

    expect(trackLabel('العربية · تلقائية'), findsOneWidget);
    // البلوك قفل لوحده لما الإجابة وصلت.
    expect(find.text('استنى شوية… بندوّر على ترجمة ولا لا'), findsNothing);
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
    await _close(tester);
  });

  test('اختيار اللغة بيمشي مع العنصر ويترجع بعد إعادة التشغيل', () {
    final item = DownloadItem(
      id: 'x',
      title: 'فيديو',
      label: '720p',
      phase: DownloadPhase.done,
      subtitle: const SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
      subtitlePath: 'Movies/Safi/فيديو.ar.vtt',
    );
    final again = DownloadItem.fromJson(item.toJson());
    expect(again.subtitle?.code, 'ar');
    expect(again.subtitlePath, 'Movies/Safi/فيديو.ar.vtt');
    expect(again.subtitleTracks, isEmpty);
  });

  testWidgets('١٦٠ لغة: القايمة المصغّرة عربي وإنجليزي وزرار الإظهار', (tester) async {
    final tracks = <SubtitleTrack>[
      const SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://example.com/ar'),
      const SubtitleTrack(code: 'en', name: 'English', url: 'https://example.com/en'),
      for (var i = 0; i < 158; i++)
        SubtitleTrack(code: 'x$i', name: 'Language $i', auto: true, url: 'https://example.com/$i'),
    ];
    await _openSheet(tester, _media(tracks));
    await _answer(tester);

    // المصغّرة: عربي وإنجليزي بس — مش ١٢ لغة زي الأول.
    expect(trackLabel('العربية · تلقائية'), findsOneWidget);
    expect(find.text('الإنجليزية'), findsOneWidget);
    expect(trackLabel('Language 0 · تلقائية'), findsNothing);
    expect(find.text('المزيد'), findsOneWidget);

    await tester.ensureVisible(find.text('المزيد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('المزيد'));
    await tester.pumpAndSettle();
    // بعد الإظهار: الزرار بيتحول لإخفاء، والباقي بيظهر.
    expect(find.text('المزيد'), findsNothing);
    expect(find.text('أقل'), findsOneWidget);
    expect(trackLabel('Language 0 · تلقائية'), findsOneWidget);

    await tester.ensureVisible(find.text('أقل'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('أقل'));
    await tester.pumpAndSettle();
    expect(find.text('المزيد'), findsOneWidget);
    expect(trackLabel('Language 0 · تلقائية'), findsNothing);
  });

  group('خدمة الترجمة أول طريقة', () {
    TranscriptApi api(Future<TranscriptHttpResponse> Function(Uri) fetch) =>
        TranscriptApi(fetcher: fetch, timeout: const Duration(milliseconds: 50));

    // القايمة من المحرك بس: لغة الخدمة اللي المحرك مش عنده مايظهرش صف ليها،
    // لأن الصف اللي بيظهر لازم يكون قابل للتنزيل فعلًا.
    testWidgets('لغات الخدمة مش بتتعرض لو المحرك مالوش ترجمة', (tester) async {
      await _openSheet(
        tester,
        _media(const <SubtitleTrack>[], checked: false),
        videoUrl: 'https://youtu.be/erjMgola4fQ',
        transcriptApi: api((uri) async => const TranscriptHttpResponse(
              200,
              '{"availableLanguages":[{"languageCode":"en","label":"English","auto":false},'
              '{"languageCode":"en-orig","label":"English (auto-generated)","auto":true}]}',
            )),
      );
      await _answer(tester, settle: false);
      await tester.pumpAndSettle();

      expect(find.text('الإنجليزية'), findsNothing);
      expect(trackLabel('الإنجليزية · تلقائية'), findsNothing);
      // ولسه بيدوّر: المحرك ماردّش، فمفيش ادعاء إن فيه أو مفيش.
      expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
      await _close(tester);
    });

    // «مفيش ترجمة» بتتقال لما المحرك يقولها هو، مش لما الخدمة ترجّع قايمة فاضية.
    testWidgets('المحرك قال مفيش ترجمة: بتقول مفيش ترجمة', (tester) async {
      await _openSheet(
        tester,
        _media(const <SubtitleTrack>[], checked: true),
        videoUrl: 'https://youtu.be/x',
        transcriptApi: api((uri) async => const TranscriptHttpResponse(200, '{"availableLanguages":[]}')),
      );
      await _answer(tester, settle: false);
      await tester.pumpAndSettle();
      expect(find.text('مفيش ترجمة في الفيديو ده.'), findsOneWidget);
      await _close(tester);
    });

    testWidgets('٥٠٢ + المحرك رجّع لغات: بنعرض لغات المحرك', (tester) async {
      await _openSheet(
        tester,
        _media(const <SubtitleTrack>[
          SubtitleTrack(code: 'ar', name: 'Arabic', url: 'https://example.com/ar.vtt'),
        ]),
        videoUrl: 'https://youtu.be/x',
        transcriptApi: api((uri) async => const TranscriptHttpResponse(502, 'bad gateway')),
      );
      await _answer(tester, settle: false);
      await tester.pumpAndSettle();
      expect(find.text('العربية'), findsOneWidget);
      expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
      await _close(tester);
    });

    testWidgets('الخدمة فشلت والمحرك مالوش ترجمة: السطر بيقول السبب', (tester) async {
      await _openSheet(
        tester,
        _media(const <SubtitleTrack>[]),
        videoUrl: 'https://youtu.be/x',
        transcriptApi: api((uri) async => const TranscriptHttpResponse(502, 'bad gateway')),
      );
      await _answer(tester, settle: false);
      await tester.pumpAndSettle();
      // المحرك رد رد فعلي إن الفيديو مالوش ترجمة: دي إجابة، مش فشل، حتى لو
      // خدمة الترجمة الخارجية فشلت. كود الخدمة مايبانش للمستخدم.
      expect(find.text('مفيش ترجمة في الفيديو ده.'), findsOneWidget);
      expect(find.textContaining('502'), findsNothing);
      expect(find.text('ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.'), findsNothing);
      await _close(tester);
    });
  });


  testWidgets('علامة الإلغاء في سطر البحث بتقفله من غير ما يقول إن مفيهوش ترجمة', (tester) async {
    await _openSheet(tester, _media(const <SubtitleTrack>[], checked: false));
    await _answer(tester, settle: false);
    expect(find.text('بندوّر على ترجمة…'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.close));
    await tester.pumpAndSettle();

    expect(find.text('بندوّر على ترجمة…'), findsNothing);
    // ماينفعش ندّعي إننا عرفنا حاجة: مفيش سطر «مفيش ترجمة» ولا سطر فشل.
    expect(find.text('مفيش ترجمة في الفيديو ده.'), findsNothing);
    expect(find.text('ماعرفتش أجيب ترجمة للفيديو ده دلوقتي. جرّب تاني بعد شوية.'), findsNothing);
    await _close(tester);
  });
}

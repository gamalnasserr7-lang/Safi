// أدوات معاينة: بيرسم الشاشات الحقيقية ويحفظها PNG من غير جهاز.
//
// مش جزء من بوابة الاختبارات (مكانه tool/ مش test/)، وبيشتغل بـ:
//   flutter test tool/preview_test.dart
//
// كل شاشة هنا هي نفس الويدجت اللي التطبيق بيرسمه، بالثيم الحقيقي والخط
// الحقيقي. القنوات الأصلية بتتستب بس، والويدجت نفسه مابيتلمسش.
import 'dart:io';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
// GlobalWidgetsLocalizations بس: الباقي بقى من material_ui و
// cupertino_ui، واستيراد flutter_localizations كله بيعمل ambiguous_import.
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/download_settings_screen.dart';
import 'package:safi_app/screens/downloads_screen.dart';
import 'package:safi_app/screens/player_screen.dart';
import 'package:safi_app/screens/transcript_screen.dart';
import 'package:safi_app/models/download_settings.dart';
import 'package:safi_app/services/suggest_service.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/transcript.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';
import 'package:safi_app/services/player_logic.dart';
import 'package:safi_app/widgets/format_sheet.dart';
import 'package:safi_app/widgets/playlist_sheet.dart';
import 'package:safi_app/widgets/search_field.dart';

/// ثيم التطبيق نفسه، وبس بنضيف عيلة احتياطية للخط: خط التطبيق عربي،
/// والأرقام واللاتيني بيتاخدوا من Roboto. على الجهاز النظام بيعمل ده لوحده،
/// وهنا لازم يتقال صريح.
/// ثيم التطبيق نفسه من غير أي إضافة.
///
/// قبل كده كان الهارنس بيضيف عيلة احتياطية بنفسه، واللي كان بيخبّي حقيقة
/// إن التطبيق نفسه معتمد على اختيار النظام للخط البديل. السلسلة بقت في
/// الثيم (kFontFallback)، فالمعاينة بقت بتورّي اللي الجهاز هيوريه فعلًا.
ThemeData previewTheme() => buildTheme();


const String outDir = '/downloads/previews';
const Size phone = Size(390, 844);

final GlobalKey shotKey = GlobalKey();

Future<void> loadFonts() async {
  // الخط العربي لوحده في عيلته، وروبو في عيلة تانية بتتحدد كاحتياط في الثيم:
  // خلط الاتنين في عيلة واحدة بيخلّي بعض الحروف العربية تطلع مربعات.
  final arabic = FontLoader('Noto Sans Arabic')
    ..addFont(rootBundle.load('assets/fonts/NotoSansArabic-SemiBold.ttf'));
  await arabic.load();
  // روبوتو + العربي في نفس العيلة: ستايلات الأزرار في Material بتستخدم
  // Roboto مش عيلة الثيم، وعلى الجهاز النظام بيكمّلها بالخط العربي. هنا
  // لازم نعمل نفس الحاجة، وإلا نص الزرار يطلع مربعات.
  // روبوتو لوحده في عيلته. قبل كده كان الخط العربي بيتحط معاه في نفس
  // العيلة كحل مؤقت، وده كان بيخلي العيلة الاحتياطية نفسها من غير الرموز
  // (· — %) فتطلع مربعات. السلسلة بقت في الثيم، فمش محتاجين الحيلة دي.
  final latin = FontLoader('Roboto')
    ..addFont(File('/tmp/flutter/bin/cache/artifacts/material_fonts/Roboto-Regular.ttf')
        .readAsBytes()
        .then((bytes) => ByteData.view(bytes.buffer)));
  await latin.load();
  final icons = FontLoader('MaterialIcons')
    ..addFont(File('/tmp/flutter/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf')
        .readAsBytes()
        .then((bytes) => ByteData.view(bytes.buffer)));
  await icons.load();
}

/// استبدال القنوات الأصلية: بنرجّع قيم آمنة بدل ما نلمس الويدجت.
void stubChannels() {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  for (final name in <String>[
    'safi/ytdlp',
    'safi/folder',
    'safi/textfolder',
    'safi/pip',
    'safi/playback',
    'safi/share',
    'safi/route',
    'safi/crash',
    'safi/update',
    'safi/files',
    'safi/admin',
  ]) {
    messenger.setMockMethodCallHandler(MethodChannel(name), (call) async {
      switch (call.method) {
        case 'storage':
          return <String, Object?>{'ok': true, 'free': 4200000000, 'total': 64000000000};
        case 'appVersionName':
          return '1.0.0';
        case 'saveFolders':
          return <String, String>{
            'video': 'Movies/Safi',
            'audio': 'Music/Safi',
          };
        case 'diagnostics':
          return null;
        default:
          return null;
      }
    });
  }
}


/// حفظ PNG: toImage جوه runAsync (المسار اللي بيشتغل في بيئة بلا جهاز).
Future<void> savePng(WidgetTester tester, String name) async {
  final boundary =
      shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(outDir).createSync(recursive: true);
    File('$outDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
  // تفريغ الشجرة: أنيميشن أو مؤقّت بيفضل شغّال بيمنع الاختبار يقفل.
  await tester.pumpWidget(const SizedBox.shrink());
  await tester.pump(const Duration(seconds: 1));
}

Future<void> shoot(WidgetTester tester, String name, Widget child,
    {Size size = phone, Future<void> Function(WidgetTester)? afterPump}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: MaterialApp(
        theme: previewTheme(),
        debugShowCheckedModeBanner: false,
        // نص الأزرار في Material بياخد ستايله من labelLarge، والستايل الصريح
        // في styleFrom بيستبدله بعيلة null. على الجهاز النظام بيكمّل بالخط
        // العربي؛ هنا بنفرض الخط كـDefaultTextStyle للشجرة كلها.
        builder: (context, child) => DefaultTextStyle.merge(
          style: const TextStyle(
            fontFamily: 'Noto Sans Arabic',
            fontFamilyFallback: <String>['Roboto'],
          ),
          child: child ?? const SizedBox.shrink(),
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: child,
        ),
      ),
    ),
  );
  await tester.pump(const Duration(milliseconds: 400));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
  if (afterPump != null) await afterPump(tester);
  final boundary =
      shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2.0);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  Directory(outDir).createSync(recursive: true);
  File('$outDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
}

/// تصوير الشجرة الحالية من غير ما نعيد بناءها: للنوافذ اللي بتفتح فوق
/// الشاشة (قائمة التصفية مثلًا) وهي جوّه نفس حدود الرسم.
Future<void> captureNow(WidgetTester tester, String name) async {
  final boundary =
      shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  await tester.runAsync(() async {
    final image = await boundary.toImage(pixelRatio: 2.0);
    final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
    Directory(outDir).createSync(recursive: true);
    File('$outDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
    image.dispose();
  });
}

DownloadItem card(String id, String title, DownloadPhase phase,
        {String label = '360p · Safi', bool textOnly = false, double percent = 0}) =>
    DownloadItem(
      id: id,
      title: title,
      label: label,
      phase: phase,
      percent: percent,
      savedPath: '/storage/emulated/0/Movies/Safi/$id.mp4',
      expectedBytes: 12400000,
      transcriptPath: textOnly ? 'content://media/$id.txt' : null,
      subtitlePath: id == 'c1' ? '/storage/emulated/0/Movies/Safi/c1.ar.srt' : null,
    );


/// فتح شيت الجودة بنفس إعداد التطبيق: عربي + اتجاه rtl على مستوى
/// MaterialApp (app.dart:86-97). من غير كده الشيت — وهو route فوق
/// الـNavigator — بيترسم LTR والنص يطلع على الشمال في المعاينة بس.
Future<void> openSheet(WidgetTester tester) async {
  tester.view.physicalSize = phone;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await pumpSheet(tester);
}

/// نفس الشيت، من غير ما يحدد مقاس الشاشة أو يفتحه: بيتنادى من الاختبارات
/// اللي بتغيّر المقاس أو حجم الخط.
Future<void> pumpSheet(WidgetTester tester) async {
  await tester.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: MaterialApp(
        theme: previewTheme(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          backgroundColor: SafiColors.background,
          body: SafiBackground(
            child: Center(
              // الزرار شغّال للدوس بس مش ظاهر.
              child: Opacity(
                opacity: 0,
                child: TextButton(
                  onPressed: () => showFormatSheet(
                    context: tester.element(find.byType(Scaffold)),
                    media: _media(),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle,
                        {embedSubtitle = false,
                        hardSubtitle = false,
                        transcript = true}) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

/// قايمة تشغيل للتجربة: عناوين عربية ومدد مختلفة، زي اللي في الشيت الحقيقي.
PlaylistInfo _playlistPreview() => PlaylistInfo(
  title: 'قايمة تشغيل',
  items: <PlaylistItem>[
    for (var i = 1; i <= 6; i++)
      PlaylistItem(
        id: 'pl$i',
        title: 'حلقة $i — ازاي تذاكر صح من غير ما تتعب',
        url: 'https://www.youtube.com/watch?v=pl$i',
        durationSeconds: 600 + i * 97,
      ),
  ],
);

/// شيت القايمة: نفس إعداد التطبيق (عربي + rtl على مستوى MaterialApp).
Future<void> pumpPlaylistSheet(WidgetTester tester) async {
  tester.view.physicalSize = phone;
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: shotKey,
      child: MaterialApp(
        theme: previewTheme(),
        debugShowCheckedModeBanner: false,
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Scaffold(
          backgroundColor: SafiColors.background,
          body: SafiBackground(
            child: Center(
              child: Opacity(
                opacity: 0,
                child: TextButton(
                  onPressed: () => showPlaylistSheet(
                    context: tester.element(find.byType(Scaffold)),
                    playlist: _playlistPreview(),
                    onNext: (_) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
}

void main() {
  setUpAll(() async {
    TestWidgetsFlutterBinding.ensureInitialized();
    await loadFonts();
    stubChannels();
  });

  testWidgets('downloads card list', (tester) async {
    await shoot(
      tester,
      '01_downloads_cards',
      Scaffold(
        backgroundColor: SafiColors.background,
        body: ListView(
          padding: const EdgeInsets.fromLTRB(16, 20, 16, 20),
          children: <Widget>[
            DownloadRow(item: card('c1', 'حلقة ١٢ — ازاي تذاكر صح', DownloadPhase.done)),
            const SizedBox(height: 10),
            DownloadRow(item: card('c2', 'مقطوعة موسيقية هادية', DownloadPhase.done, label: 'صوت · M4A')),
            const SizedBox(height: 10),
            DownloadRow(item: card('c3', 'ملخص المحاضرة — نص فقط', DownloadPhase.done, label: 'نص فقط · عربي + إنجليزي', textOnly: true)),
            const SizedBox(height: 10),
            DownloadRow(item: card('c4', 'فيديو بينزل دلوقتي', DownloadPhase.running, percent: 42)),
            const SizedBox(height: 10),
            DownloadRow(item: card('c5', 'فيديو وقف', DownloadPhase.paused, percent: 68)),
          ],
        ),
      ),
    );
  });

  testWidgets('transcript reader', (tester) async {
    final cues = <Cue>[
      Cue(start: Duration.zero, end: const Duration(seconds: 3), text: 'النهارده بنتكلم عن حاجة مهمة'),
      Cue(start: const Duration(seconds: 3), end: const Duration(seconds: 6), text: 'وهي إن الوقت اللي بيضيع في الحاجات الصغيرة'),
      Cue(start: const Duration(seconds: 6), end: const Duration(seconds: 9), text: 'بيبقى أكبر بكتير من اللي إحنا فاكرينه.'),
      Cue(start: const Duration(seconds: 12), end: const Duration(seconds: 15), text: 'فخلينا نشوف الأول إيه اللي بياخد وقتنا فعلًا'),
      Cue(start: const Duration(seconds: 15), end: const Duration(seconds: 18), text: 'وبعدها نشوف إزاي نقلله.'),
    ];
    await shoot(
      tester,
      '02_transcript_reader',
      TranscriptScreen(
        transcript: Transcript(
          title: 'حلقة ١٢ — ازاي تذاكر صح',
          arabic: cues,
          // النص الأصلي موجود كمان: ده اللي بيخلي «نسخ الاتنين» يظهر،
          // وهو الحالة الحقيقية لملف فيه ترجمة وأصل.
          original: <Cue>[
            Cue(start: Duration.zero, end: const Duration(seconds: 3), text: 'Today we are talking about something important'),
            Cue(start: const Duration(seconds: 3), end: const Duration(seconds: 6), text: 'and how the time we lose on small things'),
            Cue(start: const Duration(seconds: 6), end: const Duration(seconds: 9), text: 'is much bigger than we think.'),
          ],
          originalLabel: 'إنجليزي',
          platform: 'يوتيوب',
          durationSeconds: 754,
          savedAt: DateTime(2026, 12, 31),
        ),
        onShare: (_) {},
        onOpenFile: () {},
        onOpenTranscriptsFolder: () {},
      ),
    );
  });

  testWidgets('download settings', (tester) async {
    await shoot(
      tester,
      '03_download_settings',
      DownloadSettingsScreen(
        settings: const DownloadSettings(),
        onChanged: (_) {},
        pickFolder: () async => null,
        resetFolder: () async {},
      ),
    );
  });

  testWidgets('player toolbar', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          home: PlayerScreen(
            title: 'حلقة ١٢ — ازاي تذاكر صح',
            url: '/storage/emulated/0/Movies/Safi/c1.mp4',
            isLocal: true,
            subtitles: const <SubtitleTrack>[],
            quality: '1080p',
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    // لمسة بتظهر شريط الأدوات.
    await tester.tap(find.byKey(const ValueKey<String>('player-tap-layer')));
    await tester.pump(const Duration(milliseconds: 300));
    await savePng(tester, '04_player_toolbar');
  });


  // المشغّل بعد إعادة التصميم: فيديو وهمي (مش ملف حقيقي) عشان الشكل
  // يتشاف بالظبط زي ما هيطلع على الجهاز.
  Widget playerFrame({int seconds = 0, bool playing = false}) => PlayerView(
        title: 'حلقة ١٢ — ازاي تذاكر صح',
        quality: '1080p',
        ready: true,
        position: const Duration(minutes: 3, seconds: 21),
        duration: const Duration(minutes: 12, seconds: 34),
        // واقف: الشريط بيظهر دايمًا، فالصورة بتوري التصميم كامل.
        playing: playing,
        cueText: 'الترجمة لازم تفضل ظاهرة والشريط مخفي.',
        hasTracks: true,
        trackLabel: 'عربي',
        tapSeekSeconds: seconds,
        onTapSeekSeconds: (_) {},
        onPlayPause: () {},
        onSeek: (_) {},
        onPickTracks: () {},
        onRetryTrack: () {},
        onClose: () {},
        onSpeed: () {},
        onRepeat: () {},
        onMute: () {},
        onFit: () {},
        onPrev: () {},
        onNext: () {},
        onQueue: () {},
        queueLength: 3,
        onPip: () {},
        onBackgroundAudio: () {},
        video: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[Color(0xFF1B2436), Color(0xFF0A0E16)],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
          ),
        ),
      );

  testWidgets('player redesign', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: const Color(0xFF0A0E16),
            body: playerFrame(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '14_player_redesign');
  });

  testWidgets('player redesign - 360dp large text', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: const Color(0xFF0A0E16),
            body: playerFrame(),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '15_player_redesign_360');
  });

  testWidgets('player redesign - caption with the bar hidden', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: const Color(0xFF0A0E16),
            body: playerFrame(playing: true),
          ),
        ),
      ),
    );
    // شغّال: الشريط بيختفي لوحده بعد ٣ ثواني، والترجمة بتنزل تحت معاه.
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(seconds: 4));
    await tester.pump(const Duration(milliseconds: 400));
    await savePng(tester, '16_player_caption_hidden');
  });

  testWidgets('playlist sheet - bulk download button', (tester) async {
    await pumpPlaylistSheet(tester);
    await savePng(tester, '17_playlist_sheet');
  });

  testWidgets('search suggestions', (tester) async {
    await shoot(
      tester,
      '06_search_suggestions',
      Scaffold(
        backgroundColor: SafiColors.background,
        body: Padding(
          padding: const EdgeInsets.fromLTRB(16, 24, 16, 0),
          child: Align(
            alignment: Alignment.topCenter,
            child: SearchField(
              onSubmitted: (_) {},
              onChanged: (_) {},
              busy: false,
              suggestClient: SuggestClient(fetch: (_) async => '["ازاي",[["ازاي تذاكر بتركيز",0],["ازاي تنظم وقتك",0],["ازاي تحفظ بسرعة",0]],{"k":1}]'),
            ),
          ),
        ),
      ),
    );
    await tester.enterText(find.byType(TextField), 'ازاي');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 300));
  await tester.pump(const Duration(milliseconds: 300));
    await savePng(tester, '06_search_suggestions');
  });

  testWidgets('format sheet - subtitle toggles', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await savePng(tester, '07_subtitle_sheet');
  });

  testWidgets('format sheet - subtitle mode step', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('العربية').first);
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    await savePng(tester, '08_subtitle_mode_step');
  });

  testWidgets('format sheet - text only tab', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-text')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await savePng(tester, '08_text_only_tab');
  });

  testWidgets('format sheet - mode cards', (tester) async {
    await openSheet(tester);
    // قبل أي اختيار: الكروت التلاتة بس، مفيش صفوف ولا زرار.
    await savePng(tester, '09_sheet_cards');
  });

  testWidgets('format sheet - video mode', (tester) async {
    await openSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await savePng(tester, '10_sheet_video_mode');
  });

  testWidgets('format sheet - 360dp large text', (tester) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await pumpSheet(tester);
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump(const Duration(milliseconds: 300));
    await savePng(tester, '13_sheet_360_large');
  });

  testWidgets('player overlay', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: PlayerView(
              title: 'حلقة ١٢ — ازاي تذاكر صح',
              quality: '1080p',
              ready: true,
              position: const Duration(minutes: 3, seconds: 34),
              duration: const Duration(minutes: 12, seconds: 34),
              playing: true,
              onPlayPause: () {},
              onSeek: (_) {},
              onPickTracks: () {},
              onRetryTrack: () {},
              onClose: () {},
              speed: 1,
              onSpeed: () {},
              repeat: PlayerRepeat.all,
              onRepeat: () {},
              onMute: () {},
              onFit: () {},
              onPrev: () {},
              onNext: () {},
              onQueue: () {},
              queueLength: 3,
              onPip: () {},
              onBackgroundAudio: () {},
              // فيديو بحجم كامل: من غيره الـStack بياخد حجم أصغر
              // والمجموعة السفلية تطلع مزحلقة لليمين في المعاينة بس.
              video: const SizedBox.expand(
                child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: <Color>[
                      Color(0xFF2B3A5C),
                      Color(0xFF141821),
                      Color(0xFF0A0C10),
                    ],
                  ),
                ),
                  child: Center(
                    child: Icon(
                      Icons.movie_creation_outlined,
                      size: 64,
                      color: Color(0x33FFFFFF),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '11_player_overlay');
  });

  testWidgets('player overlay - large text', (tester) async {
    tester.view.physicalSize = phone;
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: PlayerView(
              title: 'حلقة ١٢ — ازاي تذاكر صح',
              quality: '1080p',
              ready: true,
              position: const Duration(minutes: 3, seconds: 34),
              duration: const Duration(minutes: 12, seconds: 34),
              playing: true,
              onPlayPause: () {},
              onSeek: (_) {},
              onPickTracks: () {},
              onRetryTrack: () {},
              onClose: () {},
              speed: 1,
              onSpeed: () {},
              repeat: PlayerRepeat.all,
              onRepeat: () {},
              onMute: () {},
              onFit: () {},
              onPrev: () {},
              onNext: () {},
              onQueue: () {},
              queueLength: 3,
              onPip: () {},
              onBackgroundAudio: () {},
              video: const ColoredBox(color: Color(0xFF141821)),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '12_player_overlay_large');
  });

  // 360dp في الوضع الأفقي مع خط ١.٦ وترجمة طويلة: المساحة الضيقة اللي
  // العمود ممكن يفيض فيها. الشريط واقف (playing: false) عشان يظهر.
  testWidgets('player 360dp landscape - long caption at 1.6 text', (tester) async {
    tester.view.physicalSize = const Size(780, 360);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          home: Scaffold(
            backgroundColor: Colors.black,
            body: PlayerView(
              title: 'حلقة ١٢ — ازاي تذاكر صح',
              quality: '1080p',
              ready: true,
              position: const Duration(minutes: 3, seconds: 21),
              duration: const Duration(minutes: 12, seconds: 34),
              playing: false,
              tapSeekSeconds: 10,
              onTapSeekSeconds: (_) {},
              cueText: 'الترجمة لازم تفضل ظاهرة والشريط مخفي، ولو السطر طال '
                  'أكتر من سطرين بيتقطع بنقط بدل ما يغطي الصورة كلها.',
              hasTracks: true,
              trackLabel: 'عربي',
              onPlayPause: () {},
              onSeek: (_) {},
              onPickTracks: () {},
              onRetryTrack: () {},
              onClose: () {},
              onSpeed: () {},
              onRepeat: () {},
              onMute: () {},
              onFit: () {},
              onPrev: () {},
              onNext: () {},
              onQueue: () {},
              queueLength: 3,
              onPip: () {},
              onBackgroundAudio: () {},
              video: const ColoredBox(color: Color(0xFF141821)),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '18_player_360_landscape_large');
  });

  // عرض ٣٦٠ مع ترجمة طويلة: سطرين وبس، والباقي نقط. من غير الحد ده
  // العمود كان بيكبر لحد ما يغطي الصورة.
  testWidgets('player 360 wide - long caption clamps', (tester) async {
    tester.view.physicalSize = const Size(360, 640);
    tester.view.devicePixelRatio = 1.0;
    tester.platformDispatcher.textScaleFactorTestValue = 1.6;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    await tester.pumpWidget(
      RepaintBoundary(
        key: shotKey,
        child: MaterialApp(
          theme: previewTheme(),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const <Locale>[Locale('ar'), Locale('en')],
          localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: child ?? const SizedBox.shrink(),
          ),
          // شريط إيماءات أسفل الشاشة: ٢٤ نقطة، زي ما بيحصل على الجهاز.
          home: Builder(
            builder: (context) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(bottom: 24),
                viewPadding: const EdgeInsets.only(bottom: 24),
              ),
              child: Scaffold(
            backgroundColor: Colors.black,
            body: PlayerView(
              title: 'حلقة ١٢ — ازاي تذاكر صح',
              quality: '1080p',
              ready: true,
              position: const Duration(minutes: 3, seconds: 21),
              duration: const Duration(minutes: 12, seconds: 34),
              playing: false,
              tapSeekSeconds: 10,
              onTapSeekSeconds: (_) {},
              cueText: 'الترجمة لازم تفضل ظاهرة والشريط مخفي، ولو السطر طال '
                  'أكتر من سطرين بيتقطع بنقط بدل ما يغطي الصورة كلها، '
                  'والكلام الزيادة مش بيزق الأدوات ولا بيطلع برا الشاشة.',
              hasTracks: true,
              trackLabel: 'عربي',
              onPlayPause: () {},
              onSeek: (_) {},
              onPickTracks: () {},
              onRetryTrack: () {},
              onClose: () {},
              onSpeed: () {},
              onRepeat: () {},
              onMute: () {},
              onFit: () {},
              onPrev: () {},
              onNext: () {},
              onQueue: () {},
              queueLength: 3,
              onPip: () {},
              onBackgroundAudio: () {},
              video: const ColoredBox(color: Color(0xFF141821)),
            ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 200));
    await tester.pump(const Duration(milliseconds: 200));
    await savePng(tester, '19_player_360_long_caption');
  });
  // ---------- معاينات محتاجة موافقة قبل التنفيذ ----------

  // الشاشة نفسها بتتحط جوّه Scaffold في التطبيق: من غيره مفيش Material
  // لخانة البحث وقائمة ⋮، والهارنس بيرسم مستطيلات خطأ.
  Widget downloadsWith(List<DownloadItem> items) => Scaffold(
        backgroundColor: SafiColors.background,
        body: DownloadsScreen(
        folders: SaveFolders.fallback,
        items: items,
        onCancel: (_) {},
        onRemove: (_) {},
        onRetry: (_) {},
        onOpen: (_) {},
        onOpenSubtitle: (_) {},
        onOpenTranscript: (_) {},
        onExportPdf: (_) {},
        onShare: (_) {},
        onOpenFolder: (_) {},
        onPause: (_) {},
        onResume: (_) {},
        onMoveUp: (_) {},
        onMoveDown: (_) {},
        onSubtitle: (_) {},
        canMoveUp: (_) => false,
        canMoveDown: (_) => false,
      ));

  DownloadItem done(String id, String title, String label, int seconds,
          {bool audio = false, int mb = 96}) =>
      DownloadItem(
        id: id,
        title: title,
        label: label,
        phase: DownloadPhase.done,
        percent: 100,
        durationSeconds: seconds,
        isAudio: audio,
        kind: audio ? FormatKind.audio : FormatKind.video,
        expectedBytes: mb * 1024 * 1024,
        savedPath: '/storage/emulated/0/Download/Safi/$id',
      );

  testWidgets('downloads screen 360', (tester) async {
    await shoot(
      tester,
      '10_downloads_360',
      downloadsWith(<DownloadItem>[
        done('a', 'حلقة ١٢ — ازاي تذاكر صح', '1080p · MP4', 762, mb: 96),
        done('b', 'مقطوعة موسيقية هادية', 'صوت · M4A', 214, audio: true, mb: 8),
        done('c', 'ملخص المحاضرة — نص فقط', '720p · MP4', 431, mb: 41),
        done('d', 'طريقة تحضير القهوة المقطرة', '1080p · MP4', 1311, mb: 210),
        done('e', 'مراجعة سريعة للفصل التالت', '480p · MP4', 523, mb: 33),
        done('f', 'بودكاست عن النوم', 'صوت · M4A', 2402, audio: true, mb: 24),
      ]),
      size: const Size(360, 640),
    );
  });

  // قائمة التصفية مفتوحة: اختبار لوحده لأن الهارنس بيقفل بعد أول تصوير
  // في العملية الواحدة.
  testWidgets('downloads funnel 360', (tester) async {
    await shoot(
      tester,
      '11_downloads_funnel_360',
      downloadsWith(<DownloadItem>[
        done('a', 'حلقة ١٢ — ازاي تذاكر صح', '1080p · MP4', 762, mb: 96),
        done('b', 'مقطوعة موسيقية هادية', 'صوت · M4A', 214, audio: true, mb: 8),
        done('c', 'ملخص المحاضرة — نص فقط', '720p · MP4', 431, mb: 41),
        done('d', 'طريقة تحضير القهوة المقطرة', '1080p · MP4', 1311, mb: 210),
        done('e', 'مراجعة سريعة للفصل التالت', '480p · MP4', 523, mb: 33),
        done('f', 'بودكاست عن النوم', 'صوت · M4A', 2402, audio: true, mb: 24),
      ]),
      size: const Size(360, 640),
      afterPump: (tester) async {
        await tester.tap(
            find.byKey(const ValueKey<String>('downloads-media-filter')));
        await tester.pump(const Duration(milliseconds: 320));
        await tester.pump(const Duration(milliseconds: 200));
      },
    );
  });

  /// مقترح: اختيار مكان الترجمة. النص ده لسه مش منفّذ.
  Widget modeChooser() => Container(
        color: const Color(0x99000000),
        alignment: Alignment.bottomCenter,
        child: Container(
          decoration: const BoxDecoration(
            color: SafiColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const Text('الترجمة في الفيديو', style: SafiText.section),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: SafiColors.gold.withValues(alpha: 0.10),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SafiColors.gold, width: 1),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.check_circle_rounded, size: 18, color: SafiColors.gold),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const <Widget>[
                          Text('في المعرض والتطبيقات (ثابتة)',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: SafiColors.text)),
                          SizedBox(height: 3),
                          Text('جزء من الصورة، وبتاخد وقت أطول في التنزيل.',
                              style: TextStyle(fontSize: 11.5, color: SafiColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.03),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: SafiColors.edge, width: 0.8),
                ),
                child: Row(
                  children: <Widget>[
                    const Icon(Icons.radio_button_unchecked_rounded, size: 18, color: SafiColors.muted),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const <Widget>[
                          Text('في صافي وVLC فقط (سريعة)',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700, color: SafiColors.text)),
                          SizedBox(height: 3),
                          Text('ملف جنب الفيديو، ومابيبانش في المعرض.',
                              style: TextStyle(fontSize: 11.5, color: SafiColors.muted)),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () {},
                style: FilledButton.styleFrom(
                  backgroundColor: SafiColors.gold,
                  foregroundColor: SafiColors.background,
                  minimumSize: const Size.fromHeight(44),
                ),
                child: const Text('تنزيل'),
              ),
            ],
          ),
        ),
      );

  testWidgets('subtitle mode chooser 360', (tester) async {
    await shoot(tester, '12_subtitle_mode_360', modeChooser(),
        size: const Size(360, 640));
  });

  /// قائمة اختيار الترجمة: نفس شكل الشيت الموجود، بأسماء اللغات.
  Widget pickerSheet({required bool empty}) => Container(
        color: const Color(0x99000000),
        alignment: Alignment.bottomCenter,
        child: Container(
          decoration: const BoxDecoration(
            color: SafiColors.surface,
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          padding: const EdgeInsets.only(bottom: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              const Padding(
                padding: EdgeInsets.fromLTRB(16, 16, 16, 6),
                child: Align(
                  alignment: Alignment.centerRight,
                  child: Text('اختار الترجمة', style: SafiText.section),
                ),
              ),
              if (empty)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 6, 16, 18),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text('لا توجد ترجمة متاحة لهذا الفيديو.', style: SafiText.meta),
                  ),
                ),
              for (final label in <String>['العربية', 'English', 'Français', 'الإنجليزية · تلقائية'])
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
                  child: Row(
                    children: <Widget>[
                      const Icon(Icons.subtitles_outlined, size: 17, color: SafiColors.gold),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Text(label,
                            style: const TextStyle(fontSize: 13, color: SafiColors.text)),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      );

  testWidgets('subtitle picker 360', (tester) async {
    await shoot(tester, '13_subtitle_picker_360', pickerSheet(empty: false),
        size: const Size(360, 640));
  });

  testWidgets('subtitle picker empty 360', (tester) async {
    await shoot(tester, '14_subtitle_picker_empty_360', pickerSheet(empty: true),
        size: const Size(360, 640));
  });

  // ---------- صفحة الـPDF: معاينة تخطيط، مش ملف الـPDF نفسه ----------

  final sampleCues = <Cue>[
    Cue(start: Duration.zero, end: const Duration(seconds: 2), text: 'النهارده هنتكلم عن حاجة'),
    Cue(start: const Duration(seconds: 2), end: const Duration(seconds: 4), text: 'النهارده هنتكلم عن حاجة بنعملها كل يوم'),
    Cue(start: const Duration(seconds: 4), end: const Duration(seconds: 7), text: 'النهارده هنتكلم عن حاجة بنعملها كل يوم من غير ما نفكر فيها.'),
    Cue(start: const Duration(seconds: 7), end: const Duration(seconds: 10), text: 'بنقيس كمية البن، وبنضبط درجة الطحن،'),
    Cue(start: const Duration(seconds: 10), end: const Duration(seconds: 13), text: 'وبنسيب المية توصل لدرجة الحرارة الصح قبل ما نصب.'),
    Cue(start: const Duration(seconds: 13), end: const Duration(seconds: 16), text: 'الخطوة دي لوحدها بتفرق في الطعم أكتر من أي أداة غالية.'),
    Cue(start: const Duration(seconds: 16), end: const Duration(seconds: 19), text: 'بعد كده بنصب على مرتين،'),
    Cue(start: const Duration(seconds: 19), end: const Duration(seconds: 22), text: 'بعد كده بنصب على مرتين، عشان البن يتشرّب المية بالتساوي.'),
    Cue(start: const Duration(seconds: 22), end: const Duration(seconds: 25), text: 'لو الطعم لسه مر، جرّب طحن أخشن شوية.'),
    Cue(start: const Duration(seconds: 25), end: const Duration(seconds: 28), text: 'ولو الطعم حامض زيادة، ابقى اطحن أنعم.'),
  ];

  Widget pdfPage(List<String> paragraphs) => Container(
        color: const Color(0xFF3A3A3A),
        alignment: Alignment.topCenter,
        child: Container(
          width: 595,
          height: 842,
          color: Colors.white,
          padding: const EdgeInsets.all(42),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text('ازاي تعمل قهوة أحسن في البيت',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                        fontFamily: 'Noto Sans Arabic',
                        fontSize: 17,
                        height: 1.25,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF111111))),
                const SizedBox(height: 8),
                for (final line in <String>[
                  'المدة: 12:42',
                  'اللغة: العربية',
                  'https://www.youtube.com/watch?v=example',
                  '2027-01-01',
                ])
                  Padding(
                    padding: const EdgeInsets.only(bottom: 3),
                    child: Text(line,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                            fontFamily: 'Noto Sans Arabic',
                            fontSize: 10.5,
                            height: 1.25,
                            color: Color(0xFF555555))),
                  ),
                const SizedBox(height: 6),
                for (final paragraph in paragraphs)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Text(paragraph,
                        textAlign: TextAlign.right,
                        style: const TextStyle(
                            fontFamily: 'Noto Sans Arabic',
                            fontSize: 12,
                            height: 1.25,
                            color: Color(0xFF111111))),
                  ),
              ],
            ),
          ),
        ),
      );

  testWidgets('pdf page preview', (tester) async {
    final paragraphs = narrativeParagraphs(sampleCues);
    // النص الحقيقي من نفس الدالة اللي الـPDF بياخد منها: ملف نصي للمراجعة.
    final text = StringBuffer()
      ..writeln('ازاي تعمل قهوة أحسن في البيت')
      ..writeln('المدة: 12:42')
      ..writeln('اللغة: العربية')
      ..writeln('https://www.youtube.com/watch?v=example')
      ..writeln('2027-01-01')
      ..writeln();
    for (final paragraph in paragraphs) {
      text.writeln(paragraph);
      text.writeln();
    }
    Directory(outDir).createSync(recursive: true);
    File('$outDir/sample_export.txt').writeAsStringSync('${text.toString().trimRight()}\n');
    await shoot(tester, '15_pdf_page', pdfPage(paragraphs),
        size: const Size(595, 842));
  });

}

MediaInfo _media() => const MediaInfo(
      title: 'حلقة ١٢ — ازاي تذاكر صح',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 754,
      formats: <FormatOption>[
        FormatOption(
          id: 'v1080',
          label: '1080p',
          sub: '1080p · 90 م.ب',
          kind: FormatKind.video,
          height: 1080,
          sizeBytes: 90000000,
          formatId: 'v1080',
        ),
        FormatOption(
          id: 'v720',
          label: '720p',
          sub: '720p · 45 م.ب',
          kind: FormatKind.video,
          height: 720,
          sizeBytes: 45000000,
          formatId: 'v720',
        ),
        FormatOption(
          id: 'a140',
          label: 'صوت',
          sub: '3 م.ب',
          kind: FormatKind.audio,
          formatId: 'a140',
        ),
      ],
      subtitles: <SubtitleTrack>[
        SubtitleTrack(code: 'en', name: 'English', auto: false, url: 'https://x/en.vtt'),
        SubtitleTrack(
          code: 'ar',
          name: 'العربية',
          auto: false,
          url: 'https://x/ar.vtt',
          translateTo: 'ar',
        ),
      ],
    );


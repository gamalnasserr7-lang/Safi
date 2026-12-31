// أدوات معاينة: بيرسم الشاشات الحقيقية ويحفظها PNG من غير جهاز.
//
// مش جزء من بوابة الاختبارات (مكانه tool/ مش test/)، وبيشتغل بـ:
//   flutter test tool/preview_test.dart
//
// كل شاشة هنا هي نفس الويدجت اللي التطبيق بيرسمه، بالثيم الحقيقي والخط
// الحقيقي. القنوات الأصلية بتتستب بس، والويدجت نفسه مابيتلمسش.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/download_settings_screen.dart';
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
        case 'isShieldInstalled':
          return false;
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

Future<void> shoot(WidgetTester tester, String name, Widget child) async {
  tester.view.physicalSize = phone;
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
  final boundary =
      shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
  final image = await boundary.toImage(pixelRatio: 2.0);
  final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
  Directory(outDir).createSync(recursive: true);
  File('$outDir/$name.png').writeAsBytesSync(bytes!.buffer.asUint8List());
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


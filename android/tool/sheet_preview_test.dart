import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:cupertino_ui/cupertino_ui.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart' show FontLoader;
// GlobalWidgetsLocalizations بس: الباقي بقى من material_ui و
// cupertino_ui، واستيراد flutter_localizations كله بيعمل ambiguous_import.
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/screens/vault_lock_needed_screen.dart';
import 'package:safi_app/screens/vault_screen.dart';
import 'package:safi_app/services/vault_lock.dart';
import 'package:safi_app/widgets/download_actions_sheet.dart';

/// معاينة شيت الأفعال اللي بيفتح من الثلاث نقط.
final GlobalKey shotKey = GlobalKey();

void main() {
  setUpAll(() async {
    final arabic = FontLoader('Noto Sans Arabic')
      ..addFont(rootBundleLoad());
    await arabic.load();
    final icons = FontLoader('MaterialIcons')
      ..addFont(
        File(
          '/tmp/flutter/bin/cache/artifacts/material_fonts/'
          'MaterialIcons-Regular.otf',
        ).readAsBytes().then((bytes) => ByteData.view(bytes.buffer)),
      );
    await icons.load();
    final latin = FontLoader('Roboto')
      ..addFont(
        File(
          '/tmp/flutter/bin/cache/artifacts/material_fonts/'
          'Roboto-Regular.ttf',
        ).readAsBytes().then((bytes) => ByteData.view(bytes.buffer)),
      );
    await latin.load();
  });

  testWidgets('vault lock needed', (tester) async {
    const size = Size(390, 844);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        // نفس إعداد التطبيق: عربي واتجاه من اليمين. من غير السطرين دول
        // الودجت بيتحسب LTR، والمعاينة تطلع معكوسة والتطبيق نفسه سليم.
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: RepaintBoundary(
          key: shotKey,
          child: VaultLockNeededScreen(lock: VaultLock()),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(shotKey),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('/downloads/previews').createSync(recursive: true);
      File('/downloads/previews/27_vault_lock_needed.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('vault library', (tester) async {
    const size = Size(390, 844);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final item = DownloadItem(
      id: 'v1',
      title: 'تلاوة جميلة من سورة الحديد للشيخ د. عبدالله القرافي — مغرب',
      label: '360p',
      phase: DownloadPhase.done,
      savedPath: '/data/user/0/com.safi.safi_app/files/vault/abc.mp4',
      durationSeconds: 280,
      expectedBytes: 21000000,
    )..inVault = true;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        // نفس إعداد التطبيق: عربي واتجاه من اليمين. من غير السطرين دول
        // الودجت بيتحسب LTR، والمعاينة تطلع معكوسة والتطبيق نفسه سليم.
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: RepaintBoundary(
          key: shotKey,
          child: VaultScreen(
            lock: VaultLock(),
            items: <DownloadItem>[item],
            onOpen: (_) {},
            onShare: (_) {},
            onRestore: (_) {},
            onDelete: (_) {},
            onSecuritySettings: () {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(shotKey),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('/downloads/previews').createSync(recursive: true);
      File('/downloads/previews/28_vault_library.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });

  testWidgets('download actions sheet', (tester) async {
    const size = Size(390, 520);
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    final item = DownloadItem(
      id: 'a',
      title: 'كراش كورس الأوتومشن n8n — الحلقة ١٢',
      label: '480p',
      phase: DownloadPhase.done,
      url: 'https://www.youtube.com/watch?v=abc123',
      savedPath: '/storage/emulated/0/Movies/Safi/v.mp4',
      subtitlePath: '/storage/emulated/0/Movies/Safi/v.ar.srt',
      durationSeconds: 754,
      expectedBytes: 96000000,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        // نفس إعداد التطبيق: عربي واتجاه من اليمين. من غير السطرين دول
        // الودجت بيتحسب LTR، والمعاينة تطلع معكوسة والتطبيق نفسه سليم.
        locale: const Locale('ar'),
        supportedLocales: const <Locale>[Locale('ar')],
        localizationsDelegates: const <LocalizationsDelegate<dynamic>>[
          GlobalMaterialLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
        ],
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        ),
        home: Material(
          color: const Color(0xFF0B0E14),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: RepaintBoundary(
              key: shotKey,
              child: Material(
                color: SafiColors.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                child: DownloadActionsSheet(
                  item: item,
                  onVault: () {},
                  onConvertAudio: () {},
                  onShare: () {},
                  onDelete: () {},
                  onExportPdf: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final boundary = tester.renderObject<RenderRepaintBoundary>(
      find.byKey(shotKey),
    );
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      Directory('/downloads/previews').createSync(recursive: true);
      File('/downloads/previews/26_actions_sheet.png')
          .writeAsBytesSync(bytes!.buffer.asUint8List());
    });
  });
}

Future<ByteData> rootBundleLoad() async {
  final bytes = await File(
    '/workspace/repo/android/assets/fonts/NotoSansArabic-SemiBold.ttf',
  ).readAsBytes();
  return ByteData.view(bytes.buffer);
}

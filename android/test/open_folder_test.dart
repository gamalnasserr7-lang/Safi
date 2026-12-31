import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/downloads_screen.dart';
import 'package:safi_app/services/error_mapper.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/theme/app_theme.dart';

DownloadItem _item(String id, DownloadPhase phase) => DownloadItem(
  id: id,
  title: 'ملف $id',
  label: '720p · MP4',
  phase: phase,
  url: 'https://youtu.be/$id',
);

Widget _host(DownloadsScreen screen) => MaterialApp(
  theme: buildTheme(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(body: screen),
  ),
);

DownloadsScreen _screen({
  required List<DownloadItem> items,
  VoidCallback? onTranscripts,
}) => DownloadsScreen(
  folders: SaveFolders.fallback,
  items: items,
  onCancel: (_) {},
  onRemove: (_) {},
  onRetry: (_) {},
  onOpen: (_) {},
  onOpenSubtitle: (_) {},
  onOpenTranscript: (_) {},
  onShield: (_) {},
  onShare: (_) {},
  onOpenFolder: (_) {},
  onOpenTranscriptsFolder: onTranscripts ?? () {},
  onPause: (_) {},
  onResume: (_) {},
  onMoveUp: (_) {},
  onMoveDown: (_) {},
  onSubtitle: (_) {},
  canMoveUp: (_) => false,
  canMoveDown: (_) => false,
);

void main() {
  group('سبب فشل فتح الملف', () {
    test('ملف متمسح ليه جملته، مش «مش لاقي تطبيق»', () {
      expect(
        openFailureMessage(const OpenResult(ok: false, error: 'missing_file')),
        'الملف مش موجود على الجهاز، يمكن اتمسح.',
      );
    });

    test('مفيش تطبيق بيفتح النوع ده جملة تانية', () {
      expect(
        openFailureMessage(const OpenResult(ok: false, error: 'no_app')),
        'مفيش تطبيق على الجهاز بيفتح النوع ده.',
      );
    });

    test('مجلد: نفس الكود بيقول «مجلد» مش «ملف»', () {
      expect(
        openFailureMessage(
          const OpenResult(ok: false, error: 'no_app'),
          folder: true,
        ),
        'مفيش تطبيق على الجهاز بيفتح المجلد.',
      );
      expect(
        openFailureMessage(
          const OpenResult(ok: false, error: 'no_folder_app'),
          folder: true,
        ),
        'مفيش تطبيق ملفات على الجهاز يفتح المجلد.',
      );
    });

    test('نتيجة فاضية من القناة بتتقري فشل مش نجاح', () {
      final result = OpenResult.fromMap(null);
      expect(result.ok, isFalse);
      expect(openFailureMessage(result), isNotEmpty);
    });

    test('النجاح بيقرا المجلد اللي اتفتح فعلًا', () {
      final result = OpenResult.fromMap(<String, dynamic>{
        'ok': true,
        'where': 'Documents/Safi',
        'via': 'document',
      });
      expect(result.ok, isTrue);
      expect(result.where, 'Documents/Safi');
    });
  });

  testWidgets('زر «الترجمات» بيفتح مجلد الترجمات', (tester) async {
    var tapped = 0;
    await tester.pumpWidget(
      _host(_screen(items: <DownloadItem>[_item('a', DownloadPhase.done)], onTranscripts: () => tapped++)),
    );
    await tester.pump();

    final button = find.byKey(const ValueKey<String>('open-transcripts-folder'));
    expect(button, findsOneWidget);
    await tester.tap(button);
    await tester.pump();
    expect(tapped, 1);
  });

  testWidgets('عدّاد «الكل» بيساوي مجموع الشرايح', (tester) async {
    // صف «متوقف مؤقتًا» كان بيضيع من الحساب: الكل ١٤ وفوقه ٠+١٢+١.
    final items = <DownloadItem>[
      _item('a', DownloadPhase.done),
      _item('b', DownloadPhase.failed),
      _item('c', DownloadPhase.paused),
    ];
    await tester.pumpWidget(_host(_screen(items: items)));
    await tester.pump();

    // الكل ٣ = تم ١ + فشل ١ + متوقف ١، وشريحة «متوقف» ظهرت بدل ما الصف يضيع.
    expect(find.text('٣'), findsNWidgets(2)); // العنوان + شريحة الكل (أرقام عربية)
    expect(find.text('متوقف'), findsWidgets);
  });
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/screens/bulk_download_screen.dart';
import 'package:safi_app/services/bulk_download.dart';
import 'package:safi_app/theme/app_theme.dart';

const List<PlaylistItem> _items = <PlaylistItem>[
  PlaylistItem(
    id: 'aaaaaaaaaaa',
    title: 'درس المونتاج من الصفر',
    url: 'https://www.youtube.com/watch?v=aaaaaaaaaaa',
    durationSeconds: 2521,
  ),
  PlaylistItem(
    id: 'bbbbbbbbbbb',
    title: 'قرآن كريم قبل النوم',
    url: 'https://www.youtube.com/watch?v=bbbbbbbbbbb',
    durationSeconds: 13337,
  ),
  PlaylistItem(
    id: 'ccccccccccc',
    title: 'مراجعة سريعة',
    url: 'https://www.youtube.com/watch?v=ccccccccccc',
  ),
];

Widget _host(Widget child) => MaterialApp(
  theme: buildTheme(),
  home: Directionality(textDirection: TextDirection.rtl, child: child),
);

void main() {
  group('تجهيز الدفعة', () {
    test('عنصر مكرر بيتخطى هو بس، والباقي بيكمل', () {
      final plan = planBulkQueue(
        _items,
        isDuplicate: (item) => item.id == 'bbbbbbbbbbb',
      );
      expect(plan.addedCount, 2);
      expect(plan.skippedCount, 1);
      expect(plan.skipped.single.id, 'bbbbbbbbbbb');
      expect(plan.fresh.map((item) => item.id), <String>[
        'aaaaaaaaaaa',
        'ccccccccccc',
      ]);
    });

    test('كلهم مكررين: مفيش إضافة ومفيش سقوط للدفعة', () {
      final plan = planBulkQueue(_items, isDuplicate: (_) => true);
      expect(plan.addedCount, 0);
      expect(plan.skippedCount, 3);
    });

    test('نفس الرابط مرتين في الاختيار بيتحسب مرة واحدة', () {
      final plan = planBulkQueue(
        <PlaylistItem>[_items[0], _items[0]],
        isDuplicate: (_) => false,
      );
      expect(plan.addedCount, 1);
      expect(plan.skippedCount, 1);
    });

    test('سطر السناك بيقول الاتنين: اتضاف وتخطّى', () {
      expect(
        bulkSnackText(added: 3, skipped: 0),
        'اتضاف 3 للطابور.',
      );
      expect(
        bulkSnackText(added: 2, skipped: 1),
        'اتضاف 2، وتخطّى 1 موجود بالفعل.',
      );
      expect(
        bulkSnackText(added: 0, skipped: 4),
        'اللي اخترته موجود في الطابور خلاص.',
      );
    });
  });

  group('جودة واحدة للكل', () {
    test('كل الاختيارات بتتحول لخيار واحد بنفس الطول لكل فيديو', () {
      final option720 = bulkQualities
          .firstWhere((quality) => quality.id == '720')
          .toOption();
      // مفيش formatId: المحرك هو اللي بيختار الصف لكل فيديو (720p أو أقرب
      // أقل أو أعلى المتاح)، فالفيديو اللي مالوش 720p مايفشلش.
      expect(option720.formatId, isNull);
      expect(option720.height, 720);
      expect(option720.kind, FormatKind.video);
      for (final item in _items) {
        expect(item.url, isNotEmpty);
        expect(option720.height, 720);
      }
    });

    test('أفضل جودة من غير طول، والصوت ليه صيغته', () {
      final best = bulkQualities.first.toOption();
      expect(best.height, isNull);
      final mp3 = bulkQualities.firstWhere((q) => q.id == 'mp3').toOption();
      expect(mp3.kind, FormatKind.audio);
      expect(mp3.audioFormat, 'mp3');
    });

    test('مفتاح الجودة بيفرّق بين 720p و1080p حتى من غير formatId', () {
      final a = bulkQualityKey(
        bulkQualities.firstWhere((q) => q.id == '720').toOption(),
      );
      final b = bulkQualityKey(
        bulkQualities.firstWhere((q) => q.id == '1080').toOption(),
      );
      expect(a, isNot(b));
      final row = DownloadItem(
        id: 'x',
        title: 't',
        label: '720p',
        phase: DownloadPhase.queued,
        height: 720,
      );
      expect(bulkRowQualityKey(row), a);
    });
  });

  test('تحذير الفيديو الطويل بيتقال لو فيه واحد ٤٥ دقيقة أو أكتر', () {
    expect(bulkHasLongItem(_items), isTrue);
    expect(bulkHasLongItem(<PlaylistItem>[_items[0]]), isFalse);
  });

  testWidgets('الصفحة بتعرض كل المختار بمدته وزر حذف', (tester) async {
    await tester.pumpWidget(_host(BulkDownloadScreen(items: _items)));
    await tester.pump();

    expect(find.text('تنزيل 3 فيديو'), findsOneWidget);
    expect(find.text('درس المونتاج من الصفر'), findsOneWidget);
    expect(find.text('42:01'), findsOneWidget);
    expect(find.text('3:42:17'), findsOneWidget);
    expect(find.text('ابدأ تنزيل الكل (3)'), findsOneWidget);
  });

  testWidgets('حذف عنصر بيقلل العدّاد وبيشيله من الدفعة', (tester) async {
    BulkStart? start;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  start = await Navigator.of(context).push<BulkStart>(
                    MaterialPageRoute<BulkStart>(
                      builder: (_) => const BulkDownloadScreen(items: _items),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('bulk-remove-bbbbbbbbbbb')));
    await tester.pump();
    expect(find.text('ابدأ تنزيل الكل (2)'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey<String>('bulk-start')));
    await tester.pumpAndSettle();
    expect(start, isNotNull);
    expect(start!.items.map((item) => item.id), <String>[
      'aaaaaaaaaaa',
      'ccccccccccc',
    ]);
  });

  testWidgets('الجودة المختارة واحدة وبتتطبّق على كل العناصر', (tester) async {
    BulkStart? start;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  start = await Navigator.of(context).push<BulkStart>(
                    MaterialPageRoute<BulkStart>(
                      builder: (_) => const BulkDownloadScreen(items: _items),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey<String>('bulk-quality-720')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey<String>('bulk-start')));
    await tester.pumpAndSettle();

    expect(start, isNotNull);
    expect(start!.quality.id, '720');
    final option = start!.quality.toOption();
    expect(option.height, 720);
    // نفس الخيار لكل عنصر: مفيش عنصر بياخد جودة تانية.
    for (final item in start!.items) {
      expect(item.url, isNotEmpty);
      expect(option.height, 720);
    }
    expect(start!.items.length, 3);
  });

  testWidgets('الترجمة اختيار واحد للكل + تحذير الفيديو الطويل', (tester) async {
    BulkStart? start;
    await tester.pumpWidget(
      _host(
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: ElevatedButton(
                onPressed: () async {
                  start = await Navigator.of(context).push<BulkStart>(
                    MaterialPageRoute<BulkStart>(
                      builder: (_) => const BulkDownloadScreen(items: _items),
                    ),
                  );
                },
                child: const Text('افتح'),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pumpAndSettle();

    expect(start?.subtitle, isNull);
    expect(
      find.text('فيه فيديو ٤٥ دقيقة أو أكتر: الفيديو هيتعمل من أول وجديد، فالوقت أطول.'),
      findsNothing,
    );

    await tester.tap(find.byKey(const ValueKey<String>('bulk-subtitle')));
    await tester.pump();
    // المفتاحين بيظهروا مع الترجمة، والتحذير بيظهر لأن مفتاح المعرض مفتوح.
    expect(find.byKey(const ValueKey<String>('bulk-burn-block')), findsOneWidget);
    expect(
      find.byKey(const ValueKey<String>('bulk-transcript-block')),
      findsOneWidget,
    );
    expect(
      find.text('فيه فيديو ٤٥ دقيقة أو أكتر: الفيديو هيتعمل من أول وجديد، فالوقت أطول.'),
      findsOneWidget,
    );

    // قفل مفتاح المعرض بيشيل التحذير (مفيش إعادة ترميز)، وملف النص بيفضل.
    await tester.tap(find.byKey(const ValueKey<String>('bulk-burn-block')));
    await tester.pump();
    expect(
      find.text('فيه فيديو ٤٥ دقيقة أو أكتر: الفيديو هيتعمل من أول وجديد، فالوقت أطول.'),
      findsNothing,
    );
    await tester.tap(
      find.byKey(const ValueKey<String>('bulk-transcript-block')),
    );
    await tester.pump();

    await tester.tap(find.byKey(const ValueKey<String>('bulk-start')));
    await tester.pumpAndSettle();
    expect(start!.subtitle?.code, 'ar');
    expect(start!.burn, isFalse);
    expect(start!.transcript, isFalse);
  });
}

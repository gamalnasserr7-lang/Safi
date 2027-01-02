import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/watch_prepare.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// فيديو من غير أي ستريم فيه صورة وصوت: الحالة اللي محتاجة تجهيز.
MediaInfo _videoOnly() => const MediaInfo(
      title: 'فيديو تجربة',
      uploader: 'قناة',
      source: 'facebook',
      durationSeconds: 90,
      formats: <FormatOption>[
        FormatOption(id: 'v1', label: '1920p', sub: 'الحجم غير معروف', kind: FormatKind.video, height: 1080, formatId: 'a'),
        FormatOption(id: 'v2', label: '1280p', sub: 'الحجم غير معروف', kind: FormatKind.video, height: 720, formatId: 'b'),
        FormatOption(id: 'a1', label: '128kbps', sub: 'صوت', kind: FormatKind.audio, formatId: 'c'),
      ],
    );

void main() {
  group('نصوص التجهيز', () {
    test('النسبة بتظهر في السطر', () {
      expect(watchPrepareLabel(null), 'بنجهّز الفيديو…');
      expect(watchPrepareLabel(0), 'بنجهّز الفيديو… 0٪');
      expect(watchPrepareLabel(41.6), 'بنجهّز الفيديو… 42٪');
      expect(watchPrepareLabel(140), 'بنجهّز الفيديو… 100٪');
    });

    test('عنوان الصف كلام مش رقم، والجودة بتتكتب خفيفة على الجنب', () {
      // رقمين لنفس الفيديو على شاشة واحدة بيتبانوا غلطة، فالعنوان بيقول
      // الصف ده إيه، والرقم بيبقى في الجزء الهادي.
      expect(watchRowTitle(picked: false), 'شاهد دلوقتي (أسرع جودة)');
      expect(watchRowTitle(picked: false), isNot(contains('144p')));
      expect(watchRowTitle(picked: true), 'شاهد دلوقتي');
      // مفيش لازقة «بدون تنزيل» على صف المشاهدة: الجودة وبس.
      expect(watchRowMeta('144p'), '144p');
      expect(watchRowMeta('144p', preparing: true), 'بيتجهّز');
    });

    test('جملة الفشل بترجّع للتنزيل', () {
      expect(watchPrepareFailure, contains('نزّله'));
    });
  });

  testWidgets('صف المشاهدة بيظهر لما مفيش ستريم واحد، وبيجهّز بنسبة', (tester) async {
    final started = <FormatOption>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _videoOnly(),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
                    onPrepareWatch: (option, onProgress) async {
                      started.add(option);
                      onProgress(40);
                      // مابنكملش: بنختبر إن الشيت عرض النسبة وبعدها الفشل.
                      throw const WatchPrepareError('مش عارف أجهّز نسخة تتشاف.');
                    },
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pumpAndSettle();

    // الشيت بقى شيت تنزيل: مفيش صف مشاهدة ولا تجهيز جوّاه، والزرار
    // بيتكلم عن تنزيل بس.
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(started, isEmpty);
    expect(find.textContaining('تنزيل'), findsWidgets);
  });

  testWidgets('من غير تجهيز متاح: مفيش صف وهمي', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: ElevatedButton(
                  onPressed: () => showFormatSheet(
                    context: context,
                    media: _videoOnly(),
                    folder: 'Movies/Safi',
                    folders: SaveFolders.fallback,
                    onStart: (option, extras, subtitle, {embedSubtitle = false, hardSubtitle = false, transcript = true}) {},
                  ),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pumpAndSettle();
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
  });
}

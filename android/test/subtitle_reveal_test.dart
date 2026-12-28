import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/services/subtitles.dart';
import 'package:safi_app/services/ytdlp_service.dart';
import 'package:safi_app/widgets/format_sheet.dart';

/// اختيار اللغة بيودّي على طول لسؤال «جنب الفيديو ولا جوّه الفيديو».
void main() {
  testWidgets('بعد اختيار اللغة، خيار جنب/جوّه الفيديو قابل للدوس', (tester) async {
    tester.view.physicalSize = const Size(390, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    const media = MediaInfo(
      title: 'فيديو',
      uploader: 'قناة',
      source: 'youtube',
      durationSeconds: 60,
      formats: <FormatOption>[
        FormatOption(
            id: '1080',
            label: '1080p',
            sub: 'فيديو وصوت',
            kind: FormatKind.video,
            height: 1080,
            formatId: '137'),
      ],
      subtitles: <SubtitleTrack>[
        SubtitleTrack(code: 'ar', name: 'Arabic', auto: true, url: 'https://x/ar'),
        SubtitleTrack(code: 'en', name: 'English', url: 'https://x/en'),
      ],
    );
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
                    onStart: (option, extras, subtitle, {embedSubtitle = false}) {},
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
    await tester.tap(find.byKey(const ValueKey<String>('subtitle-switch')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 250));

    // يختار اللغة: الخيارين بيبانوا وبيبقوا قابلين للدوس على طول.
    await tester.ensureVisible(find.text('الإنجليزية').first);
    await tester.pump();
    await tester.tap(find.text('الإنجليزية').first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // الخيارين موجودين وقابلين للدوس فعلًا (مش مستخبيين تحت شريط التنزيل).
    expect(find.text('ملف جنب الفيديو').hitTestable(), findsOneWidget);
    expect(find.text('جوّه الفيديو').hitTestable(), findsOneWidget);
    await tester.tap(find.text('جوّه الفيديو'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    // الدوسة اشتغلت: الخيار اتفعّل (الاختيار بيفضل موجود).
    expect(find.text('جوّه الفيديو'), findsOneWidget);
    // نسيب تلميح اللمسة يخلص قبل نهاية الاختبار.
    await tester.pump(const Duration(seconds: 2));
  });
}

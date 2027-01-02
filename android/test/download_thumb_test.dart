import 'dart:io';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/models/models.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/download_row.dart';

/// صورة الغلاف في صف التنزيلات: الصف بياخدها من الملف اللي على القرص،
/// ومش بيرجع للأيقونة غير لما الملف يبقى مش موجود.
void main() {
  DownloadItem item(String id, {bool audio = false}) => DownloadItem(
        id: id,
        title: id,
        label: '1080p',
        phase: DownloadPhase.done,
        savedPath: '/storage/emulated/0/Movies/Safi/$id.mp4',
        expectedBytes: 148000000,
        durationSeconds: 634,
        isAudio: audio,
      );

  Future<void> pumpRow(WidgetTester tester, DownloadItem value) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Material(
          color: SafiColors.background,
          child: DownloadRow(item: value),
        ),
      ),
    );
    await tester.pump();
  }

  testWidgets('ملف الصورة موجود: الصف بيرسمه من القرص', (tester) async {
    final dir = Directory.systemTemp.createTempSync('safi-thumb');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/cover.jpg')
      ..writeAsBytesSync(Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xD9]));
    await pumpRow(tester, item('بصورة')..thumbPath = file.path);
    final images = tester.widgetList<Image>(find.byType(Image)).toList();
    expect(images.length, 1, reason: 'صف فيه صورة لازم يرسم Image واحدة');
    final provider = images.first.image;
    expect(provider, isA<FileImage>());
    expect((provider as FileImage).file.path, file.path);
  });

  testWidgets('الملف مش موجود: أيقونة النوع بترجع', (tester) async {
    await pumpRow(tester, item('ملف ضايع')..thumbPath = '/no/such/file.jpg');
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.play_circle_outline_rounded), findsOneWidget);
  });

  testWidgets('عنصر صوت: مفيش صورة حتى لو فيه مسار', (tester) async {
    final dir = Directory.systemTemp.createTempSync('safi-thumb-audio');
    addTearDown(() => dir.deleteSync(recursive: true));
    final file = File('${dir.path}/cover.jpg')
      ..writeAsBytesSync(Uint8List.fromList(<int>[0xFF, 0xD8, 0xFF, 0xD9]));
    await pumpRow(tester, item('صوت', audio: true)..thumbPath = file.path);
    expect(find.byType(Image), findsNothing);
    expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
  });
}

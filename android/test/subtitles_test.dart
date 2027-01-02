import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/subtitles.dart';

void main() {
  test('قراءة VTT', () {
    const raw = '''WEBVTT

00:00:01.000 --> 00:00:03.500
مرحبا بيكم

00:00:04.000 --> 00:00:06.000
<b>الدرس الأول</b>
السطر التاني
''';
    final cues = parseVtt(raw);
    expect(cues.length, 2);
    expect(cueAt(cues, const Duration(seconds: 2)), 'مرحبا بيكم');
    expect(cueAt(cues, const Duration(seconds: 5)), 'الدرس الأول\nالسطر التاني');
    expect(cueAt(cues, const Duration(seconds: 10)), isNull);
  });
}

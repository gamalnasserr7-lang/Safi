import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/subtitles.dart';

/// ملف VTT عربي حقيقي من يوتيوب: ترويسة WEBVTT، سطر NOTE، إعدادات كيو، وسوم
/// توقيت جوّه السطر، وسطور «متدحرجة» مكرّرة. التحويل لازم يطلع SRT نضيف:
/// أرقام كيو، توقيت بـفاصلة، ونص من غير وسوم.
void main() {
  test('VTT عربي متدحرج → SRT', () {
    final raw = File('test/fixtures/ar_rolling.vtt').readAsStringSync();
    final cues = parseCues(raw);
    final srt = cuesToSrt(cues);
    // أول ٢٥ سطر من المخرج الحقيقي، مطبوعة عشان تتراجع بالعين.
    final lines = srt.split('\n');
    for (var i = 0; i < 25 && i < lines.length; i++) {
      // ignore: avoid_print
      print('SRT|${i + 1}|${lines[i]}');
    }
    expect(srt.contains('WEBVTT'), isFalse);
    expect(srt.contains('align:start'), isFalse);
    expect(srt.contains('<c.'), isFalse);
    expect(srt.contains(' --> '), isTrue);
    expect(RegExp(r'^1\n\d\d:\d\d:\d\d,\d\d\d --> ', multiLine: true).hasMatch(srt), isTrue);
  });
}

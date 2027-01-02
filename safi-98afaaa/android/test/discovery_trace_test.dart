import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/play_trace.dart';

/// أثر الفحص: صيغة السطور وفصل المنطقتين عن بعض.
void main() {
  setUp(() => DiscoveryTrace.instance.clear());

  test('كل سطر بالصيغة وبمنطقة واحدة', () {
    final trace = DiscoveryTrace.instance;
    final id = trace.begin('quality', videoHash: 'abcd1234', source: 'probe');
    trace.log('quality', 'QUALITY_FORMATS_READY', fields: <String, String>{'formats': '7'});
    final pattern = RegExp(
      r'^SAFI_DISCOVERY trace=\S+ area=(quality|subtitle) event=[A-Z_]+ elapsed_ms=\d+ thread=dart( \S+=\S+)*$',
    );
    for (final line in trace.text().split('\n')) {
      expect(pattern.hasMatch(line), isTrue, reason: line);
    }
    expect(trace.text(), contains('trace=$id'));
    expect(trace.text().split('\n').first, contains('event=QUALITY_REQUEST_BEGIN'));
  });

  test('الجودة والترجمات ليهم معرّفين مختلفين ومابيتلخبطوش', () {
    final trace = DiscoveryTrace.instance;
    final q = trace.begin('quality');
    final s = trace.begin('subtitle');
    expect(q, isNot(s));
    trace.log('quality', 'QUALITY_REQUEST_END');
    trace.log('subtitle', 'SUBTITLE_REQUEST_END');
    expect(trace.currentText('quality'), contains('QUALITY_REQUEST_END'));
    expect(trace.currentText('quality'), isNot(contains('SUBTITLE')));
    expect(trace.currentText('subtitle'), contains('SUBTITLE_REQUEST_END'));
    expect(trace.currentText('subtitle'), isNot(contains('QUALITY')));
  });

  test('القيم اللي فيها = أو مسافة بتفضل في سطر واحد', () {
    final trace = DiscoveryTrace.instance;
    trace.begin('subtitle');
    trace.log('subtitle', 'SUBTITLE_REQUEST_ERROR', fields: <String, String>{'error': 'a b=c'});
    expect(trace.text(), contains('error=a_b_c'));
    expect(trace.text().split('\n').length, 2);
  });

  test('الوقت مونوتونيك ومابيرجعش لورا', () {
    final trace = DiscoveryTrace.instance;
    trace.begin('quality');
    for (var i = 0; i < 20; i++) {
      trace.log('quality', 'QUALITY_REQUEST_BEGIN');
    }
    final values = RegExp(r'elapsed_ms=(\d+)')
        .allMatches(trace.text())
        .map((m) => int.parse(m.group(1)!))
        .toList();
    for (var i = 1; i < values.length; i++) {
      expect(values[i], greaterThanOrEqualTo(values[i - 1]));
    }
  });
}

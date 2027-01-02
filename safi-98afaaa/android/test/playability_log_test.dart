import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/innertube.dart';
import 'package:safi_app/services/ytdlp_service.dart';

/// التشخيص الجديد: حالة الرد من يوتيوب، وكلام المحرك.
void main() {
  test('رد رفض ٩٨٦ بايت: الحالة موجودة والسبب بيتقري', () {
    const body = '{"responseContext":{},"playabilityStatus":'
        '{"status":"LOGIN_REQUIRED","reason":"Sign in to confirm you\\u2019re not a bot"},'
        '"trackingParams":"x","adBreakHeartbeatParams":"y"}';
    final info = describePlayability(body);
    expect(info['exists'], '1');
    expect(info['status'], 'LOGIN_REQUIRED');
    expect(info['reason'], contains('Sign in to confirm'));
    expect(info['subreason'], '-');
  });

  test('حجب بلد: السبب والسبب الفرعي بيتقروا', () {
    const body = '{"playabilityStatus":{"status":"UNPLAYABLE",'
        '"reason":"This video is not available in your country",'
        '"subreason":"Blocked in EG"}}';
    final info = describePlayability(body);
    expect(info['status'], 'UNPLAYABLE');
    expect(info['reason'], contains('not available in your country'));
    expect(info['subreason'], 'Blocked in EG');
  });

  test('مفيش playabilityStatus: exists=0', () {
    expect(describePlayability('{"videoDetails":{"title":"x"}}')['exists'], '0');
    expect(describePlayability('not json')['exists'], '0');
    expect(describePlayability('')['exists'], '0');
  });

  test('أي رابط في السبب بيتشال', () {
    const body = '{"playabilityStatus":{"status":"ERROR","reason":"see https://example.com/x?t=1"}}';
    final info = describePlayability(body);
    expect(info['reason'], isNot(contains('example.com')));
  });

  test('خطأ المحرك بيوصّل سطر yt-dlp نفسه', () {
    const error = YtdlpUnavailable('x', kind: 'REJECTED', engineLine: 'ERROR: Sign in to confirm');
    expect(error.kind, 'REJECTED');
    expect(error.engineLine, contains('Sign in to confirm'));
  });
}

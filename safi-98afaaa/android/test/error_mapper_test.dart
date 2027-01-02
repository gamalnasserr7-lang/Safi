import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/error_mapper.dart';

void main() {
  group('حالات الكارت التلاتة', () {
    test('مفيش نت', () {
      expect(ErrorMapper.friendlyTitle('ERROR: <urlopen error [Errno -2] Name or service not known>'), 'مفيش نت');
      expect(ErrorMapper.friendlyTitle('SocketException: Connection reset by peer'), 'مفيش نت');
    });

    test('مفيش مساحة', () {
      expect(ErrorMapper.friendlyTitle('OSError: [Errno 28] No space left on device'), 'مفيش مساحة');
      expect(ErrorMapper.friendlyTitle('مفيش مساحة كفاية.'), 'مفيش مساحة');
      expect(
        ErrorMapper.friendlyTitle('ERROR: Postprocessing: Conversion failed! ffmpeg: No space left on device'),
        'مفيش مساحة',
      );
    });

    test('الفيديو مش متاح', () {
      expect(
        ErrorMapper.friendlyTitle('ERROR: [youtube] abc: Private video. Sign in if you have been granted access'),
        'الفيديو مش متاح',
      );
      expect(ErrorMapper.friendlyTitle('ERROR: [youtube] abc: Video unavailable'), 'الفيديو مش متاح');
      expect(
        ErrorMapper.friendlyTitle(
          'ERROR: [youtube] abc: The uploader has not made this video available in your country',
        ),
        'الفيديو مش متاح',
      );
    });

    test('أي فشل تاني مابيقولش أي حاجة على الكارت', () {
      const sabr = 'ERROR: unable to download video data: HTTP Error 403: Forbidden';
      expect(ErrorMapper.friendlyState(sabr), FriendlyState.neutral);
      expect(ErrorMapper.friendlyTitle(sabr), isNull);
      expect(ErrorMapper.friendlyTitle('ERROR: Postprocessing: ffmpeg not found'), isNull);
      expect(
        ErrorMapper.friendlyTitle(
          'ConnectivityService: Neither user 10427 nor current process has android.permission.ACCESS_NETWORK_STATE.',
        ),
        isNull,
      );
      expect(ErrorMapper.friendlyTitle(null), isNull);
    });

    test('الجملة اللي بتظهر مافهاش إنجليزي ولا كود خطأ', () {
      const raws = <String?>[
        'ERROR: <urlopen error [Errno -2] Name or service not known>',
        'OSError: [Errno 28] No space left on device',
        'ERROR: [youtube] abc: Private video',
      ];
      for (final raw in raws) {
        final title = ErrorMapper.friendlyTitle(raw);
        expect(title, isNotNull, reason: 'for: $raw');
        expect(RegExp(r'[A-Za-z]').hasMatch(title!), isFalse, reason: 'for: $raw');
        expect(title.contains('403'), isFalse);
      }
    });
  });
}

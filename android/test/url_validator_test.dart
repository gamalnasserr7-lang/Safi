import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/url_validator.dart';

void main() {
  group('بيرفض', () {
    const rejected = <String, String>{
      'file:///etc/passwd': 'file://',
      'file:///storage/emulated/0/DCIM/x.mp4': 'ملف محلي',
      'content://media/external/video/media/42': 'content://',
      'javascript:alert(1)': 'javascript',
      'intent://scan/#Intent;scheme=zxing;end': 'intent',
      'ftp://example.com/video.mp4': 'ftp',
      'http://localhost:3000/video': 'localhost',
      'http://localhost/video': 'localhost',
      'http://foo.localhost/video': 'subdomain of localhost',
      'http://127.0.0.1/video': 'loopback',
      'http://127.9.9.9:8080/video': 'rest of 127/8',
      'http://0.0.0.0/video': 'this host',
      'http://10.0.0.5/video': '10/8',
      'http://172.16.0.1/video': 'start of 172.16/12',
      'http://172.31.255.254/video': 'end of 172.16/12',
      'http://192.168.1.1/video': '192.168/16',
      'http://169.254.1.1/video': 'link local',
      'http://[::1]/video': 'IPv6 loopback',
      'http://[::ffff:127.0.0.1]/video': 'IPv4 mapped loopback',
      '--exec=touch /tmp/pwned': 'flag injection',
      '-f mp4': 'leading dash',
      '': 'empty',
      '   ': 'spaces',
      'https://': 'no host',
      'https://exa\nmple.com/video': 'newline',
      'https://exa\u0000mple.com/video': 'NUL byte',
      'not a link': 'no scheme',
    };

    rejected.forEach((input, why) {
      test('$why: ${input.replaceAll('\n', '\\n')}', () {
        expect(UrlValidator.problem(input), isNotNull, reason: 'accepted $input');
        expect(UrlValidator.isAllowed(input), isFalse);
      });
    });
  });

  group('بيقبل', () {
    const accepted = <String, String>{
      'https://www.youtube.com/watch?v=dQw4w9WgXcQ': 'YouTube watch',
      'https://youtu.be/dQw4w9WgXcQ': 'YouTube short link',
      'https://m.youtube.com/watch?v=dQw4w9WgXcQ&t=42s': 'YouTube mobile with time',
      'https://www.facebook.com/watch?v=1234567890': 'Facebook watch',
      'https://fb.watch/abcDEF123/': 'Facebook short link',
      'https://www.tiktok.com/@safi.app/video/7312345678901234567': 'TikTok video',
      'https://vm.tiktok.com/ZMabc123/': 'TikTok short link',
      'http://example.com/video.mp4': 'plain http',
      'https://172.32.0.1/video': 'just outside 172.16/12',
      'https://11.0.0.1/video': 'just outside 10/8',
      'https://192.169.0.1/video': 'just outside 192.168/16',
    };

    accepted.forEach((input, why) {
      test('$why: $input', () {
        expect(UrlValidator.problem(input), isNull, reason: 'rejected $input');
        expect(UrlValidator.isAllowed(input), isTrue);
      });
    });
  });


  group('IPv6 محلي أو خاص بيترفض زي IPv4', () {
    const rejected = <String>[
      'http://[::1]/video',
      'http://[::]/video',
      'http://[fc00::1]/video',
      'http://[fd12:3456:789a::1]/video',
      'http://[fe80::1]/video',
      'http://[febf::1]/video',
      'http://[::ffff:192.168.1.1]/video',
      'http://[::ffff:7f00:1]/video',
      'http://[::ffff:10.0.0.1]/video',
      'http://[2001:db8::1]/video',
      'https://100.64.0.1/video',
    ];
    for (final input in rejected) {
      test('بيرفض $input', () {
        expect(UrlValidator.problem(input), isNotNull, reason: 'accepted $input');
      });
    }

    const accepted = <String>[
      'http://[2606:4700:4700::1111]/video',
      'http://[2001:4860:4860::8888]/video',
      'https://100.128.0.1/video',
    ];
    for (final input in accepted) {
      test('بيقبل $input', () {
        expect(UrlValidator.problem(input), isNull, reason: 'rejected $input');
      });
    }
  });

  test('سبب الرفض بيتقال بالعربي', () {
    expect(UrlValidator.problem('file:///etc/passwd'), contains('http'));
    expect(UrlValidator.problem('http://192.168.1.1/x'), contains('محلية'));
    expect(UrlValidator.problem('--exec=rm -rf /'), contains('مش صحيح'));
  });
}

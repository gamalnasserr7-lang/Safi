import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/services.dart';

import 'package:safi_app/services/shield_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('الأوضاع', () {
    test('الأسماء على السلك زي العقد', () {
      expect(ShieldMode.musicOnly.wire, 'music_only');
      expect(ShieldMode.blurOnly.wire, 'blur_only');
      expect(ShieldMode.both.wire, 'both');
    });

    test('كارت صوت: شيل الموسيقى بس (التمويه مالوش معنى)', () {
      expect(shieldModesFor(audioOnly: true), <ShieldMode>[ShieldMode.musicOnly]);
      expect(shieldModesFor(audioOnly: false), ShieldMode.values);
    });

    test('كل وضع ليه تسمية عربية', () {
      for (final mode in ShieldMode.values) {
        expect(mode.label.trim().isNotEmpty, isTrue);
      }
    });
  });

  group('الرابط', () {
    test('فاضي دلوقتي: مفيش رابط مخترع', () {
      expect(kShieldReleaseUrl, '');
      expect(shieldReleaseUrlValid(kShieldReleaseUrl), isFalse);
    });

    test('https بس', () {
      expect(shieldReleaseUrlValid('https://example.com/shield'), isTrue);
      expect(shieldReleaseUrlValid('http://example.com/shield'), isFalse);
      expect(shieldReleaseUrlValid('javascript:alert(1)'), isFalse);
      expect(shieldReleaseUrlValid(''), isFalse);
    });
  });

  group('صوت ولا فيديو', () {
    test('الامتداد هو الحكم', () {
      expect(looksLikeAudioPath('/x/a.m4a'), isTrue);
      expect(looksLikeAudioPath('/x/a.MP3'), isTrue);
      expect(looksLikeAudioPath('/x/a.mp4'), isFalse);
      expect(looksLikeAudioPath('/x/a.mkv'), isFalse);
      expect(looksLikeAudioPath('content://x/y.opus'), isTrue);
    });
  });

  group('رسائل الخطأ', () {
    test('مش متسطب: العنوان والشرح', () {
      const result = ShieldOpenResult(ok: false, err: 'not_installed');
      expect(shieldErrorText(result), shieldNotInstalledTitle);
      expect(result.notInstalled, isTrue);
      expect(shieldNotInstalledBody.contains('المساعد'), isTrue);
      expect(shieldComingSoonLabel.contains('قريبًا'), isTrue);
    });

    test('ملف ناقص وصلاحية مرفوضة', () {
      expect(
        shieldErrorText(const ShieldOpenResult(ok: false, err: 'missing_video')),
        contains('مش موجود'),
      );
      expect(
        shieldErrorText(const ShieldOpenResult(ok: false, err: 'denied')),
        contains('منع'),
      );
    });

    test('نجاح: مفيش رسالة', () {
      expect(shieldErrorText(const ShieldOpenResult(ok: true)), '');
    });
  });

  group('القناة', () {
    test('isInstalled بيرجع false لو القناة مش موجودة', () async {
      final bridge = ShieldBridge(
        channel: const MethodChannel('safi/ytdlp.test.missing'),
      );
      expect(await bridge.isInstalled(), isFalse);
    });

    test('open بيرسل الوضع والموضع ويرجع النتيجة', () async {
      Map<String, dynamic>? sent;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('safi/ytdlp.test.bridge'),
        (call) async {
          sent = Map<String, dynamic>.from(call.arguments as Map);
          return <String, String>{'ok': '1', 'err': '', 'detail': ''};
        },
      );
      final bridge =
          ShieldBridge(channel: const MethodChannel('safi/ytdlp.test.bridge'));
      final result = await bridge.open(
        video: '/storage/emulated/0/Movies/Safi/a.mp4',
        mode: ShieldMode.both,
        title: 'عنوان',
        positionMs: 1234,
        srt: '/storage/emulated/0/Movies/Safi/a.srt',
      );
      expect(result.ok, isTrue);
      expect(sent!['mode'], 'both');
      expect(sent!['positionMs'], 1234);
      expect(sent!['srt'], endsWith('.srt'));
    });

    test('رد مش متسطب بيتقري صح', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
        const MethodChannel('safi/ytdlp.test.notinstalled'),
        (call) async => <String, String>{'ok': '', 'err': 'not_installed'},
      );
      final bridge = ShieldBridge(
        channel: const MethodChannel('safi/ytdlp.test.notinstalled'),
      );
      final result = await bridge.open(
        video: '/x.mp4',
        mode: ShieldMode.musicOnly,
      );
      expect(result.ok, isFalse);
      expect(result.notInstalled, isTrue);
    });
  });
}

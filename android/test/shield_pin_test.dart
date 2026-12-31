import 'dart:math';

import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/shield_pin.dart';

void main() {
  group('SHA-256', () {
    test('متجهات معروفة', () {
      expect(
        sha256Hex(''),
        'e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855',
      );
      expect(
        sha256Hex('abc'),
        'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad',
      );
      expect(
        sha256Hex('abcdbcdecdefdefgefghfghighijhijkijkljklmklmnlmnomnopnopq'),
        '248d6a61d20638b8e5c026930c3e6039a33ce45964ff2167f6ecedd419db06c1',
      );
    });

    test('نص طويل (٦٤ بايت+) بيدخل في أكتر من بلوك', () {
      final text = 'a' * 200;
      final hash = sha256Hex(text);
      expect(hash.length, 64);
      expect(RegExp(r'^[0-9a-f]{64}$').hasMatch(hash), isTrue);
    });
  });

  group('PIN', () {
    test('التخزين ملح + بصمة، والرقم نفسه مش موجود', () {
      final pin = ShieldPin.create('1234', random: Random(7));
      expect(pin.salt.isNotEmpty, isTrue);
      expect(pin.hash.length, 64);
      expect(pin.hash.contains('1234'), isFalse);
      expect(pin.toJson().toString().contains('1234'), isFalse);
    });

    test('التحقق: الصح والغلط', () {
      final pin = ShieldPin.create('1234');
      expect(pin.verify('1234'), isTrue);
      expect(pin.verify('1235'), isFalse);
      expect(pin.verify(''), isFalse);
    });

    test('نفس الرقم بملح مختلف = بصمة مختلفة', () {
      final a = ShieldPin.create('1234', random: Random(1));
      final b = ShieldPin.create('1234', random: Random(2));
      expect(a.hash == b.hash, isFalse);
      expect(a.verify('1234'), isTrue);
      expect(b.verify('1234'), isTrue);
    });

    test('الحفظ والقراءة', () {
      final pin = ShieldPin.create('987654');
      final back = ShieldPin.fromJson(pin.toJson())!;
      expect(back.verify('987654'), isTrue);
      expect(ShieldPin.fromJson(null), isNull);
      expect(ShieldPin.fromJson(<String, dynamic>{}), isNull);
      expect(ShieldPin.fromJson(<String, dynamic>{'salt': '', 'hash': ''}), isNull);
    });

    test('شكل الرقم: ٤ لـ٦ أرقام بس', () {
      expect(isValidShieldPin('1234'), isTrue);
      expect(isValidShieldPin('123456'), isTrue);
      expect(isValidShieldPin('123'), isFalse);
      expect(isValidShieldPin('1234567'), isFalse);
      expect(isValidShieldPin('12a4'), isFalse);
      expect(isValidShieldPin(''), isFalse);
    });
  });

  group('الكولداون', () {
    test('٣ غلطات بتقفل ٣٠ ثانية، والرابعة بترفض', () {
      final attempts = PinAttempts();
      final now = DateTime(2026, 12, 30, 20);
      expect(attempts.registerFailure(now), 0);
      expect(attempts.registerFailure(now), 0);
      expect(attempts.registerFailure(now), 30);
      expect(attempts.isLocked(now), isTrue);
      expect(attempts.allow(now), isFalse);
      expect(attempts.cooldownSecondsLeft(now), 30);
      // بعد ما الوقت يعدّي، مسموح تاني.
      final later = now.add(const Duration(seconds: 31));
      expect(attempts.isLocked(later), isFalse);
      expect(attempts.allow(later), isTrue);
    });

    test('النجاح بيصفّر العدّاد', () {
      final attempts = PinAttempts();
      final now = DateTime(2026, 12, 30, 20);
      attempts.registerFailure(now);
      attempts.registerFailure(now);
      attempts.registerSuccess();
      expect(attempts.failures, 0);
      expect(attempts.isLocked(now), isFalse);
      // محاولة فاشلة واحدة بعد النجاح مابتقفلش.
      expect(attempts.registerFailure(now), 0);
    });
  });
}

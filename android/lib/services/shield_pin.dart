/// PIN اختياري لدرع صافي.
///
/// القواعد: الرقم نفسه مايتخزنش أبدًا. بيتخزن ملح عشوائي + SHA-256(ملح+رقم)
/// بس، والتحقق بيتم بنفس الحساب. مفيش أي لوج فيه الرقم.
///
/// SHA-256 مكتوب هنا بلغة Dart صافية عن قصد: مفيش اعتمادية جديدة على
/// البوابة، والتنفيذ متحقَّق منه بمتجهات معروفة في الاختبارات.
library;

import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

const List<int> _k = <int>[
  0x428a2f98, 0x71374491, 0xb5c0fbcf, 0xe9b5dba5, 0x3956c25b, 0x59f111f1,
  0x923f82a4, 0xab1c5ed5, 0xd807aa98, 0x12835b01, 0x243185be, 0x550c7dc3,
  0x72be5d74, 0x80deb1fe, 0x9bdc06a7, 0xc19bf174, 0xe49b69c1, 0xefbe4786,
  0x0fc19dc6, 0x240ca1cc, 0x2de92c6f, 0x4a7484aa, 0x5cb0a9dc, 0x76f988da,
  0x983e5152, 0xa831c66d, 0xb00327c8, 0xbf597fc7, 0xc6e00bf3, 0xd5a79147,
  0x06ca6351, 0x14292967, 0x27b70a85, 0x2e1b2138, 0x4d2c6dfc, 0x53380d13,
  0x650a7354, 0x766a0abb, 0x81c2c92e, 0x92722c85, 0xa2bfe8a1, 0xa81a664b,
  0xc24b8b70, 0xc76c51a3, 0xd192e819, 0xd6990624, 0xf40e3585, 0x106aa070,
  0x19a4c116, 0x1e376c08, 0x2748774c, 0x34b0bcb5, 0x391c0cb3, 0x4ed8aa4a,
  0x5b9cca4f, 0x682e6ff3, 0x748f82ee, 0x78a5636f, 0x84c87814, 0x8cc70208,
  0x90befffa, 0xa4506ceb, 0xbef9a3f7, 0xc67178f2,
];

int _rotr(int x, int n) => ((x >> n) | (x << (32 - n))) & 0xffffffff;

/// SHA-256 للبايتات، بيرجّع ٣٢ بايت.
Uint8List sha256(List<int> input) {
  final message = List<int>.from(input);
  final bitLength = message.length * 8;
  message.add(0x80);
  while (message.length % 64 != 56) {
    message.add(0);
  }
  for (var i = 7; i >= 0; i--) {
    message.add((bitLength >> (i * 8)) & 0xff);
  }

  final h = <int>[
    0x6a09e667, 0xbb67ae85, 0x3c6ef372, 0xa54ff53a,
    0x510e527f, 0x9b05688c, 0x1f83d9ab, 0x5be0cd19,
  ];
  final w = List<int>.filled(64, 0);

  for (var offset = 0; offset < message.length; offset += 64) {
    for (var i = 0; i < 16; i++) {
      final j = offset + i * 4;
      w[i] = ((message[j] << 24) |
              (message[j + 1] << 16) |
              (message[j + 2] << 8) |
              message[j + 3]) &
          0xffffffff;
    }
    for (var i = 16; i < 64; i++) {
      final s0 = _rotr(w[i - 15], 7) ^ _rotr(w[i - 15], 18) ^ (w[i - 15] >> 3);
      final s1 = _rotr(w[i - 2], 17) ^ _rotr(w[i - 2], 19) ^ (w[i - 2] >> 10);
      w[i] = (w[i - 16] + s0 + w[i - 7] + s1) & 0xffffffff;
    }
    var a = h[0], b = h[1], c = h[2], d = h[3];
    var e = h[4], f = h[5], g = h[6], hh = h[7];
    for (var i = 0; i < 64; i++) {
      final s1 = _rotr(e, 6) ^ _rotr(e, 11) ^ _rotr(e, 25);
      final ch = (e & f) ^ ((~e & 0xffffffff) & g);
      final temp1 = (hh + s1 + ch + _k[i] + w[i]) & 0xffffffff;
      final s0 = _rotr(a, 2) ^ _rotr(a, 13) ^ _rotr(a, 22);
      final maj = (a & b) ^ (a & c) ^ (b & c);
      final temp2 = (s0 + maj) & 0xffffffff;
      hh = g;
      g = f;
      f = e;
      e = (d + temp1) & 0xffffffff;
      d = c;
      c = b;
      b = a;
      a = (temp1 + temp2) & 0xffffffff;
    }
    h[0] = (h[0] + a) & 0xffffffff;
    h[1] = (h[1] + b) & 0xffffffff;
    h[2] = (h[2] + c) & 0xffffffff;
    h[3] = (h[3] + d) & 0xffffffff;
    h[4] = (h[4] + e) & 0xffffffff;
    h[5] = (h[5] + f) & 0xffffffff;
    h[6] = (h[6] + g) & 0xffffffff;
    h[7] = (h[7] + hh) & 0xffffffff;
  }

  final out = Uint8List(32);
  for (var i = 0; i < 8; i++) {
    out[i * 4] = (h[i] >> 24) & 0xff;
    out[i * 4 + 1] = (h[i] >> 16) & 0xff;
    out[i * 4 + 2] = (h[i] >> 8) & 0xff;
    out[i * 4 + 3] = h[i] & 0xff;
  }
  return out;
}

String _hex(List<int> bytes) =>
    bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

String sha256Hex(String text) => _hex(sha256(utf8.encode(text)));

/// PIN محفوظ: ملح + بصمة.
class ShieldPin {
  const ShieldPin({required this.salt, required this.hash});

  final String salt;
  final String hash;

  /// بيبني PIN جديد بملح عشوائي. الرقم نفسه مايتخزنش.
  factory ShieldPin.create(String pin, {Random? random}) {
    final rng = random ?? Random.secure();
    final saltBytes = List<int>.generate(16, (_) => rng.nextInt(256));
    final salt = base64Encode(saltBytes);
    return ShieldPin(salt: salt, hash: _hash(salt, pin));
  }

  static String _hash(String salt, String pin) => sha256Hex('$salt|$pin');

  bool verify(String pin) {
    final candidate = _hash(salt, pin);
    if (candidate.length != hash.length) return false;
    var diff = 0;
    for (var i = 0; i < candidate.length; i++) {
      diff |= candidate.codeUnitAt(i) ^ hash.codeUnitAt(i);
    }
    return diff == 0;
  }

  Map<String, dynamic> toJson() => <String, dynamic>{'salt': salt, 'hash': hash};

  static ShieldPin? fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return null;
    final salt = raw['salt'];
    final hash = raw['hash'];
    if (salt is! String || hash is! String) return null;
    if (salt.isEmpty || hash.isEmpty) return null;
    return ShieldPin(salt: salt, hash: hash);
  }
}

/// عدّاد محاولات الـPIN: بعد ٣ غلطات بيقف شوية، والعدّاد بيرجع لما ينجح.
class PinAttempts {
  PinAttempts({this.maxFailures = 3, this.cooldown = const Duration(seconds: 30)});

  final int maxFailures;
  final Duration cooldown;

  int _failures = 0;
  DateTime? _lockedUntil;

  int get failures => _failures;

  int cooldownSecondsLeft(DateTime now) {
    final until = _lockedUntil;
    if (until == null) return 0;
    final left = until.difference(now).inSeconds;
    return left > 0 ? left : 0;
  }

  bool isLocked(DateTime now) => cooldownSecondsLeft(now) > 0;

  bool allow(DateTime now) => !isLocked(now);

  /// محاولة فاشلة: بيرجّع ثواني الكولداون (٠ = لسه مسموح يجرّب).
  int registerFailure(DateTime now) {
    _failures += 1;
    if (_failures % maxFailures != 0) return 0;
    _lockedUntil = now.add(cooldown);
    return cooldown.inSeconds;
  }

  void registerSuccess() {
    _failures = 0;
    _lockedUntil = null;
  }
}

/// رقم سري معقول: ٤ لـ٦ أرقام، أرقام بس.
bool isValidShieldPin(String pin) => RegExp(r'^\d{4,6}$').hasMatch(pin);

/// جسر التطبيق المساعد (درع صافي).
///
/// صافي مابيعملش شيل موسيقى ولا تمويه جوه التطبيق: بيبعت الملف للمساعد لو
/// متسطب. لو مش متسطب، بيقول الحقيقة — ومابيخترعش رابط.
library;

import 'package:flutter/services.dart';

/// رابط إصدار المساعد. **فاضي عن قصد** لحد ما يكون فيه رابط حقيقي.
const String kShieldReleaseUrl = '';

/// عنوان الرسالة لما المساعد مش متسطب.
const String shieldNotInstalledTitle = 'الدرع مش متسطب';

/// السطر اللي بيشرح ليه العملية مش جوه صافي.
const String shieldNotInstalledBody =
    'شيل الموسيقى والتمويه بيحصلوا في التطبيق المساعد عشان صافي يفضل سريع.';

/// اللافتة بدل الرابط لما الرابط لسه فاضي.
const String shieldComingSoonLabel =
    'قريبًا: التطبيق المساعد مستقل لحفظ سرعة صافي';

/// الأوضاع التلاتة اللي المساعد بيفهمها.
enum ShieldMode { musicOnly, blurOnly, both }

extension ShieldModeWire on ShieldMode {
  String get wire => switch (this) {
        ShieldMode.musicOnly => 'music_only',
        ShieldMode.blurOnly => 'blur_only',
        ShieldMode.both => 'both',
      };

  String get label => switch (this) {
        ShieldMode.musicOnly => 'شيل الموسيقى',
        ShieldMode.blurOnly => 'تمويه',
        ShieldMode.both => 'الاتنين',
      };
}

/// الأوضاع المسموحة لكارت صوت: التمويه مالوش معنى على صوت.
List<ShieldMode> shieldModesFor({required bool audioOnly}) => audioOnly
    ? const <ShieldMode>[ShieldMode.musicOnly]
    : ShieldMode.values;

/// امتدادات الصوت المعروفة عندنا (اللي صافي بينتجها).
const List<String> audioExtensions = <String>[
  '.m4a',
  '.mp3',
  '.opus',
  '.ogg',
  '.aac',
  '.wav',
  '.flac',
];

/// الملف صوت؟ من الامتداد الحقيقي، مش من تخمين في الرابط.
bool looksLikeAudioPath(String path) {
  final lower = path.toLowerCase();
  for (final ext in audioExtensions) {
    if (lower.endsWith(ext)) return true;
  }
  return false;
}

/// رابط الإصدار صالح للفتح؟ https بس.
bool shieldReleaseUrlValid(String url) {
  final uri = Uri.tryParse(url.trim());
  if (uri == null) return false;
  return uri.scheme == 'https' && uri.host.isNotEmpty;
}

/// نتيجة محاولة الفتح.
class ShieldOpenResult {
  const ShieldOpenResult({required this.ok, this.err = '', this.detail = ''});

  final bool ok;
  final String err;
  final String detail;

  static const ShieldOpenResult failed =
      ShieldOpenResult(ok: false, err: 'failed');

  bool get notInstalled => err == 'not_installed';
}

/// رسالة عربية للخطأ، بلا مصطلحات إنجليزية.
String shieldErrorText(ShieldOpenResult result) {
  if (result.ok) return '';
  switch (result.err) {
    case 'not_installed':
      return shieldNotInstalledTitle;
    case 'missing_video':
      return 'الملف مش موجود على الجهاز.';
    case 'denied':
      return 'أندرويد منع المشاركة. جرّب تفتح الملف من التطبيق المساعد.';
    case 'bad_mode':
      return 'الوضع المختار مش مدعوم في المساعد.';
    default:
      return 'مش قادر أفتح المساعد. جرّب تاني.';
  }
}

class ShieldBridge {
  const ShieldBridge({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('safi/ytdlp');

  final MethodChannel _channel;

  /// المساعد متسطب **وفيه** نشاط بيستقبل الفيديو؟ السؤال ده في Kotlin،
  /// مش تخمين من اسم باكدج.
  Future<bool> isInstalled() async {
    try {
      return await _channel.invokeMethod<bool>('isShieldInstalled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// بيفتح الفيديو في المساعد على الموضع الحالي.
  Future<ShieldOpenResult> open({
    required String video,
    required ShieldMode mode,
    String title = '',
    int positionMs = 0,
    String? srt,
  }) async {
    try {
      final raw = await _channel.invokeMethod<Map<Object?, Object?>>(
        'openInShield',
        <String, dynamic>{
          'video': video,
          'srt': srt ?? '',
          'mode': mode.wire,
          'title': title,
          'positionMs': positionMs,
        },
      );
      if (raw == null) return ShieldOpenResult.failed;
      final map = raw.map((key, value) => MapEntry('$key', '$value'));
      return ShieldOpenResult(
        ok: map['ok'] == '1',
        err: map['err'] ?? '',
        detail: map['detail'] ?? '',
      );
    } catch (_) {
      return ShieldOpenResult.failed;
    }
  }
}

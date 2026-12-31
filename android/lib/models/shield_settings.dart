/// إعدادات درع صافي: مفتاح الحظر (افتراضي ON) والـPIN الاختياري.
///
/// الـPIN مطلوب قبل إطفاء الفلتر أو تغيير/شيل الـPIN. الرقم نفسه مايتخزنش:
/// ملح + SHA-256 بس (shield_pin.dart).
library;

import '../services/shield_pin.dart';

class ShieldSettings {
  const ShieldSettings({this.enabled = true, this.pin});

  /// حظر المحتوى غير اللائق. افتراضي مفتوح.
  final bool enabled;

  /// PIN اختياري (ملح + بصمة). null = مفيش PIN.
  final ShieldPin? pin;

  bool get hasPin => pin != null;

  ShieldSettings copyWith({bool? enabled, ShieldPin? pin, bool clearPin = false}) =>
      ShieldSettings(
        enabled: enabled ?? this.enabled,
        pin: clearPin ? null : (pin ?? this.pin),
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'enabled': enabled,
        'pin': pin?.toJson(),
      };

  factory ShieldSettings.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const ShieldSettings();
    final pinRaw = raw['pin'];
    return ShieldSettings(
      // أي قيمة غريبة = الفلتر مفتوح: الأمان مش بيتقفل بالغلط.
      enabled: raw['enabled'] is bool ? raw['enabled'] as bool : true,
      pin: pinRaw is Map
          ? ShieldPin.fromJson(Map<String, dynamic>.from(pinRaw))
          : null,
    );
  }
}

/// هل تتطلب العملية الحالية PIN؟
///
/// - إطفاء الفلتر: لازم PIN لو فيه PIN.
/// - تغيير/شيل PIN: لازم PIN الحالي لو فيه PIN.
/// - تشغيل الفلتر: مش محتاج حاجة (التشغيل آمن).
bool needsPinFor({
  required ShieldSettings settings,
  required bool turningOff,
  required bool changingPin,
}) {
  if (!settings.hasPin) return false;
  return turningOff || changingPin;
}

/// رسالة الخطأ الهادية للـPIN الغلط.
String pinWrongMessage({int cooldownSeconds = 0}) {
  if (cooldownSeconds > 0) {
    return 'الرقم غلط. استنى $cooldownSeconds ثانية وجرّب تاني.';
  }
  return 'الرقم مش مظبوط. جرّب تاني.';
}

/// رسالة الكولداون.
String pinCooldownMessage(int seconds) =>
    'محاولات كتير. استنى $seconds ثانية وجرّب تاني.';

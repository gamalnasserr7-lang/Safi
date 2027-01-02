import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// قفل الخزنة: قفل شاشة الهاتف أو البصمة، مش كلمة مرور جوه التطبيق.
///
/// الجسر ده بيكلّم VaultLock.kt: بيسأل هل الجهاز عليه قفل، بيفتح شاشة
/// القفل، بيشغّل/يقفل منع لقط الشاشة، وبيفتح إعدادات الأمان في الهاتف.
/// كل الحاجات دي مالهاش مقابل في Dart، ومفيش تشفير ملفات ولا مفتاح في
/// الـKeystore: الملفات جوّه مساحة التطبيق الخاصة بس.
class VaultLock {
  static const MethodChannel _channel = MethodChannel('safi/vaultlock');

  /// قفل الخزنة اللي كان بكلمة مرور ٤ أرقام وكود استرجاع: البصمات اللي
  /// اتخزنت زمان بتتشال، لأن المسار ده مالوش وجود خلاص.
  static const List<String> _legacyKeys = <String>[
    'vault.pin.v1',
    'vault.salt.v1',
    'vault.recovery.v1',
    'vault.recovery.salt.v1',
  ];

  VoidCallback? _onAutoLock;
  bool _bound = false;

  /// هل على الجهاز قفل شاشة (رقم/نمط/كلمة)؟ من غيره الخزنة ماتفتحش.
  /// [null] معناها «مش عارف»: القناة نفسها فشلت (جسر مش مسجّل، نشاط
  /// اتقفل). الفرق مهم: false معناها الجهاز مالوش قفل، وnull معناها إن
  /// سؤالنا ماردّش — والاتنين كانوا بيتعاملوا واحد، فالجسر لو وقع كان
  /// المستخدم يشوف شاشة «فعّل قفل الشاشة» وهو قافل جهازه.
  Future<bool?> deviceSecure() async {
    try {
      return await _channel.invokeMethod<bool>('deviceSecure');
    } catch (_) {
      return null;
    }
  }

  /// فتح شاشة قفل الجهاز (أو البصمة). بيرجّع true لو المستخدم عدّى.
  ///
  /// فيه مهلة: لو النافذة اتلغت من غير رد (النشاط اتقفل والنظام مارجّعش
  /// callback) الطلب كان بيفضل معلّق للأبد، وزرار الخزنة يبقى ميّت بعدها.
  /// بعد المهلة بنرجّع false، والجسر بيعتبر الطلب القديم ضايع ويقبل واحد جديد.
  Future<bool> unlock() async {
    try {
      final result = await _channel
          .invokeMethod<bool>('unlock')
          .timeout(const Duration(seconds: 90));
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// منع لقط الشاشة وتصويرها (ومعاينة الريسنت) وهي في الخزنة.
  Future<void> setSecure(bool secure) async {
    try {
      await _channel.invokeMethod<void>(
        'setSecure',
        <String, Object?>{'secure': secure},
      );
    } catch (_) {
      // مفيش نافذة نشطة: مفيش حاجة تتغير.
    }
  }

  /// شاشة قفل الشاشة في إعدادات الهاتف.
  Future<bool> openSecuritySettings() async {
    try {
      final result = await _channel.invokeMethod<bool>('openSecuritySettings');
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// القفل التلقائي: التطبيق راح للخلفية فعلاً.
  void bind(VoidCallback onAutoLock) {
    _onAutoLock = onAutoLock;
    if (_bound) return;
    _bound = true;
    _channel.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'autoLock') {
        _onAutoLock?.call();
      }
      return null;
    });
  }

  /// مسح بقايا كلمة المرور وكود الاسترجاع من تخزين التطبيق.
  Future<void> wipeLegacy() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      for (final key in _legacyKeys) {
        if (prefs.containsKey(key)) await prefs.remove(key);
      }
    } catch (_) {
      // تخزين مش مقروء: مفيش حاجة تتشال.
    }
  }
}

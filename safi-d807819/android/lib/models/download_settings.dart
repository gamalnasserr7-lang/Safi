/// إعدادات التنزيل الأربعة: المسار، أقصى عدد مهام، حد السرعة، وبيانات
/// الهاتف المحمول. الموديل هنا بيحمل القرارات (نص الملخص، خيارات السرعة،
/// متى نمنع التنزيل)، والشاشة بترسمها.
library;

/// مسار التنزيل الفعلي: مجلد صافي اللي المستخدم شايفه في الجاليري.
const String defaultDownloadFolder = 'Download/Safi';

/// خيارات حد السرعة بالكيلوبايت/ثانية. صفر = غير محدود.
const List<int> speedLimitOptions = <int>[0, 500, 1024, 2048, 5120, 10240];

class DownloadSettings {
  const DownloadSettings({
    this.maxConcurrentWifi = 2,
    this.maxConcurrentMobile = 2,
    this.speedLimitKbps = 0,
    this.mobileDataAllowed = true,
    this.folder = defaultDownloadFolder,
  });

  /// أقصى عدد تنزيلات في نفس الوقت على Wi-Fi (١–٥). الافتراضي ٢: سرعة
  /// أحسن من واحد، ومن غير ما يزاحم باقي استخدام النت.
  final int maxConcurrentWifi;

  /// أقصى عدد على بيانات الهاتف (١–٥). الافتراضي ٢ كمان، والقيمة دي
  /// بتتحفظ لو المستخدم غيّرها بنفسه.
  final int maxConcurrentMobile;

  /// حد السرعة بالكيلوبايت/ثانية. صفر = غير محدود.
  final int speedLimitKbps;

  /// التنزيل على بيانات الهاتف مسموح؟
  final bool mobileDataAllowed;

  /// مسار التنزيل. دايماً مسار صافي حقيقي، مش اسم تطبيق تاني.
  final String folder;

  DownloadSettings copyWith({
    int? maxConcurrentWifi,
    int? maxConcurrentMobile,
    int? speedLimitKbps,
    bool? mobileDataAllowed,
    String? folder,
  }) => DownloadSettings(
        maxConcurrentWifi: (maxConcurrentWifi ?? this.maxConcurrentWifi).clamp(1, 5),
        maxConcurrentMobile:
            (maxConcurrentMobile ?? this.maxConcurrentMobile).clamp(1, 5),
        speedLimitKbps: (speedLimitKbps ?? this.speedLimitKbps).clamp(0, 200000),
        mobileDataAllowed: mobileDataAllowed ?? this.mobileDataAllowed,
        folder: folder ?? this.folder,
      );

  Map<String, dynamic> toJson() => <String, dynamic>{
        'maxWifi': maxConcurrentWifi,
        'maxMobile': maxConcurrentMobile,
        'speedKbps': speedLimitKbps,
        'mobileData': mobileDataAllowed,
        'folder': folder,
      };

  /// قراءة متسامحة: أي قيمة غلط أو ناقصة بترجع للافتراضي، مفيش استثناء.
  factory DownloadSettings.fromJson(Map<String, dynamic>? raw) {
    if (raw == null) return const DownloadSettings();
    int number(String key, int fallback, int min, int max) {
      final value = raw[key];
      if (value is int) return value.clamp(min, max);
      if (value is num) return value.toInt().clamp(min, max);
      return fallback;
    }

    final folder = raw['folder'];
    return DownloadSettings(
      maxConcurrentWifi: number('maxWifi', 5, 1, 5),
      maxConcurrentMobile: number('maxMobile', 1, 1, 5),
      speedLimitKbps: number('speedKbps', 0, 0, 200000),
      mobileDataAllowed: raw['mobileData'] is bool ? raw['mobileData'] as bool : true,
      folder: folder is String && folder.trim().isNotEmpty
          ? folder
          : defaultDownloadFolder,
    );
  }

  /// «Wi-Fi: 5 مهام | بيانات الهاتف المحمول: مهمة واحدة»
  String get concurrencySummary {
    return 'Wi-Fi: ${_tasks(maxConcurrentWifi)} | '
        'بيانات الهاتف المحمول: ${_tasks(maxConcurrentMobile)}';
  }

  /// «مهمة واحدة» للمفرد، و«N مهام» للجمع — العربي مش بيقول «1 مهام».
  static String _tasks(int count) => count == 1 ? 'مهمة واحدة' : '$count مهام';

  /// «غير محدود» أو «2 ميجا/ث».
  String get speedLimitLabel => speedLabelFor(speedLimitKbps);
}

/// شكل حد السرعة للمستخدم.
String speedLabelFor(int kbps) {
  if (kbps <= 0) return 'غير محدود';
  if (kbps % 1024 == 0) return '${kbps ~/ 1024} ميجا/ث';
  if (kbps >= 1024) {
    final mb = (kbps / 1024).toStringAsFixed(1);
    return '$mb ميجا/ث';
  }
  return '$kbps كيلو/ث';
}

/// عدد التنزيلات المسموحة دلوقتي حسب نوع الشبكة.
int concurrencyFor(DownloadSettings settings, {required bool onMobileData}) =>
    onMobileData ? settings.maxConcurrentMobile : settings.maxConcurrentWifi;

/// هل نسمح بالتنزيل دلوقتي؟
///
/// القاعدة: على Wi-Fi دايماً. على بيانات الهاتف بس لو المفتاح مفتوح؛ لو
/// مقفول، المهمة بتستنى «في انتظار Wi-Fi» وبتكمّل لوحدها لما الشبكة تتغير
/// — مش بتفشل.
bool canDownloadNow(DownloadSettings settings, {required bool onMobileData}) =>
    !onMobileData || settings.mobileDataAllowed;

/// حد السرعة بالبايت/ثانية (صفر = مفيش حد). ده الرقم اللي بيتحول لسقف
/// التنزيل المباشر و`--limit-rate` للمحرك.
int speedLimitBytesPerSecond(DownloadSettings settings) =>
    settings.speedLimitKbps <= 0 ? 0 : settings.speedLimitKbps * 1024;

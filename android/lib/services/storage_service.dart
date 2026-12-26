import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/models.dart';

/// كل حاجة بتتحفظ على الجهاز: سجل التنزيلات والإعدادات وآخر تحديث للمحرك.
///
/// مفيش أي حاجة بتطلع من التطبيق. التخزين هنا هو اللي بيخلي القائمة تفضل بعد
/// ما التطبيق يتقفل، بدل ما تبدأ فاضية كل مرة.
class StorageService {
  static const String historyKey = 'downloads.history.v1';
  static const String settingsKey = 'settings.v1';
  static const String engineUpdatedKey = 'engine.lastUpdate.v1';
  static const String engineVersionKey = 'engine.version.v1';
  static const String onboardingKey = 'onboarding.done.v1';

  /// أقصى عدد عناصر في السجل. الأقدم بيتمسح أول.
  static const int maxHistory = 200;

  Future<List<DownloadItem>> loadHistory() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(historyKey);
    if (raw == null || raw.isEmpty) return <DownloadItem>[];

    final List<dynamic> decoded;
    try {
      final value = jsonDecode(raw);
      if (value is! List) return <DownloadItem>[];
      decoded = value;
    } catch (_) {
      // ملف تالف أو نسخة قديمة: بنبدأ فاضي بدل ما التطبيق يقع.
      return <DownloadItem>[];
    }

    final items = <DownloadItem>[];
    for (final entry in decoded) {
      if (entry is! Map) continue;
      try {
        final item = DownloadItem.fromJson(Map<String, dynamic>.from(entry));
        // تنزيل كان شغّال وقت ما التطبيق اتقفل: العملية ماتت، فمينفعش يفضل
        // معلّم «تنزيل» للأبد.
        if (item.phase == DownloadPhase.running) {
          item.phase = DownloadPhase.failed;
          item.message = 'التنزيل اتقطع لما التطبيق اتقفل، والملف ما اتحفظش.';
          item.speedBytesPerSecond = null;
          item.etaSeconds = null;
        }
        items.add(item);
      } catch (_) {
        // عنصر واحد مش مفهوم مايوقفش الباقي.
      }
    }
    return items.take(maxHistory).toList();
  }

  Future<void> saveHistory(List<DownloadItem> items) async {
    final prefs = await SharedPreferences.getInstance();
    final capped = items.take(maxHistory).map((item) => item.toJson()).toList();
    await prefs.setString(historyKey, jsonEncode(capped));
  }

  Future<void> clearHistory() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(historyKey);
  }

  /// هل شاشة أول تشغيل اتعرّضت قبل كده؟
  Future<bool> isOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(onboardingKey) ?? false;
  }

  Future<void> markOnboardingDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(onboardingKey, true);
  }

  /// هل فيه إعدادات محفوظة أصلًا؟ أول تشغيل لأ.
  Future<bool> hasSettings() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.containsKey(settingsKey);
  }

  Future<AppSettings> loadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(settingsKey);
    if (raw == null || raw.isEmpty) return const AppSettings();
    try {
      final value = jsonDecode(raw);
      if (value is! Map) return const AppSettings();
      return AppSettings.fromJson(Map<String, dynamic>.from(value));
    } catch (_) {
      return const AppSettings();
    }
  }

  Future<void> saveSettings(AppSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(settingsKey, jsonEncode(settings.toJson()));
  }

  /// آخر مرة اتحدّث فيها محرك yt-dlp (تاريخ ISO)، أو null لو ماحصلش.
  Future<DateTime?> loadEngineUpdateDate() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(engineUpdatedKey);
    if (raw == null || raw.isEmpty) return null;
    return DateTime.tryParse(raw);
  }

  Future<String?> loadEngineVersion() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getString(engineVersionKey);
    return value == null || value.isEmpty ? null : value;
  }

  Future<void> saveEngineUpdate({required DateTime at, String? version}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(engineUpdatedKey, at.toIso8601String());
    if (version != null && version.isNotEmpty) {
      await prefs.setString(engineVersionKey, version);
    }
  }
}

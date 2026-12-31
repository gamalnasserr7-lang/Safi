import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/download_settings.dart';
import '../models/shield_settings.dart';
import 'text_only.dart';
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
  static const String welcomeKey = 'welcome.done.v1';
  static const String diagKey = 'diag.attempts.v1';
  static const String downloadSettingsKey = 'download.settings.v1';
  static const String recentSearchesKey = 'search.recent.v1';
  static const String shieldKey = 'shield.settings.v1';
  static const String textOnlyKey = 'textonly.settings.v1';

  /// أقصى عدد عناصر في السجل. الأقدم بيتمسح أول.
  static const int maxHistory = 200;

  /// عدد محاولات التنزيل الفاشلة المحفوظة لصفحة الأدمن.
  static const int maxDiag = 5;

  /// بيضيف محاولة فاشلة لأول القائمة، ويحتفظ بآخر [maxDiag] بس.
  Future<void> addDiag(DiagRecord record) async {
    final prefs = await SharedPreferences.getInstance();
    final list = await loadDiag();
    final updated = [record, ...list].take(maxDiag).map((item) => item.toJson()).toList();
    await prefs.setString(diagKey, jsonEncode(updated));
  }

  Future<List<DiagRecord>> loadDiag() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(diagKey);
    if (raw == null || raw.isEmpty) return <DiagRecord>[];
    try {
      final value = jsonDecode(raw);
      if (value is! List) return <DiagRecord>[];
      return value.map(DiagRecord.fromJson).whereType<DiagRecord>().toList();
    } catch (_) {
      return <DiagRecord>[];
    }
  }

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

  /// آخر عمليات البحث: الأحدث الأول، وبحد أقصى ١٠.
  Future<List<String>> loadRecentSearches() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(recentSearchesKey);
    return raw ?? const <String>[];
  }

  Future<void> saveRecentSearches(List<String> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(recentSearchesKey, items.take(10).toList());
  }

  /// إعدادات التنزيل الأربعة: بتتحفظ أول ما تتغير.
  Future<DownloadSettings> loadDownloadSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(downloadSettingsKey);
    if (raw == null || raw.isEmpty) return const DownloadSettings();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return DownloadSettings.fromJson(Map<String, dynamic>.from(decoded));
      }
    } catch (_) {
      // ملف تالف: الافتراضي أحسن من شاشة فاضية.
    }
    return const DownloadSettings();
  }

  Future<void> saveDownloadSettings(DownloadSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(downloadSettingsKey, jsonEncode(settings.toJson()));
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

  /// صفحة الترحيب بتظهر مرة واحدة في العمر، مش في كل فتح.
  Future<bool> isWelcomeDone() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(welcomeKey) ?? false;
  }

  Future<void> markWelcomeDone() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(welcomeKey, true);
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

  /// إعدادات درع صافي (الفلتر + الـPIN المشفّر). أي قيمة بايظة = الفلتر مفتوح.
  Future<ShieldSettings> loadShieldSettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(shieldKey);
    if (raw == null || raw.isEmpty) return const ShieldSettings();
    try {
      final value = jsonDecode(raw);
      if (value is! Map) return const ShieldSettings();
      return ShieldSettings.fromJson(Map<String, dynamic>.from(value));
    } catch (_) {
      return const ShieldSettings();
    }
  }

  Future<void> saveShieldSettings(ShieldSettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(shieldKey, jsonEncode(settings.toJson()));
  }

  /// إعدادات تاب «نص فقط»: الوجهة والتوقيت واللغات. مستقلة عن الفيديو.
  Future<TextOnlySettings> loadTextOnlySettings() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(textOnlyKey);
    if (raw == null || raw.isEmpty) return const TextOnlySettings();
    try {
      final value = jsonDecode(raw);
      if (value is! Map) return const TextOnlySettings();
      return TextOnlySettings.fromJson(Map<String, dynamic>.from(value));
    } catch (_) {
      return const TextOnlySettings();
    }
  }

  Future<void> saveTextOnlySettings(TextOnlySettings settings) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(textOnlyKey, jsonEncode(settings.toJson()));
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

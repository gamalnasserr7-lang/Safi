import 'package:flutter/material.dart';

import '../build_flags.dart';
import '../format_utils.dart';
import '../services/update_service.dart';
import '../services/ytdlp_service.dart';
import '../widgets/contact_sheet.dart';
import '../widgets/credit_banner.dart';
import '../theme/app_theme.dart';
import 'privacy_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.folders,
    required this.wifiOnly,
    required this.defaultQuality,
    required this.concurrency,
    required this.onConcurrency,
    required this.clipboardDetection,
    required this.onClipboardDetection,
    required this.onWifiOnly,
    required this.onDefaultQuality,
    required this.onClearHistory,
    required this.engine,
    required this.engineVersion,
    required this.engineUpdatedAt,
    required this.updatingEngine,
    required this.onUpdateEngine,
    this.onOpenAdmin,
    this.installStage = UpdateInstallStage.idle,
    this.installError,
    this.onResumeInstall,
    required this.appVersion,
    this.updateFocusToken = 0,
    required this.updateStatus,
    required this.updateInfo,
    required this.updateError,
    required this.installingUpdate,
    this.updateProgress,
    this.installerPending = false,
    required this.onInstallUpdate,
  });

  final SaveFolders folders;
  final bool wifiOnly;
  final String defaultQuality;
  final int concurrency;
  final ValueChanged<int> onConcurrency;
  final bool clipboardDetection;
  final ValueChanged<bool> onClipboardDetection;
  final ValueChanged<bool> onWifiOnly;
  final ValueChanged<String> onDefaultQuality;
  final VoidCallback onClearHistory;
  final EngineStatus? engine;
  final String? engineVersion;
  final DateTime? engineUpdatedAt;
  final bool updatingEngine;
  final Future<void> Function() onUpdateEngine;

  /// بتتنادى بعد سبع دوسات على سطر الإصدار، وبعدها التأكيد بقفل الشاشة.
  final VoidCallback? onOpenAdmin;

  /// مرحلة تثبيت التحديث زي ما هي في app.dart.
  final UpdateInstallStage installStage;

  /// آخر سبب وقف التثبيت، بالعربي.
  final String? installError;

  /// بيكمّل تثبيت النسخة اللي نزلت من غير تنزيل جديد.
  final Future<void> Function()? onResumeInstall;
  final String appVersion;

  /// بيتغيّر كل مرة المستخدم يدوس على كارت التحديث في الرئيسية: بننزل لصف
  /// التحديث ونعمل عليه لمحة ذهبية خفيفة بتطفى لوحدها.
  final int updateFocusToken;
  final UpdateCheckStatus updateStatus;
  final UpdateInfo? updateInfo;
  final String? updateError;
  final bool installingUpdate;

  /// التنزيل خلص وشاشة تثبيت أندرويد بقت على وشك تظهر (أو ظهرت).
  final bool installerPending;
  /// نسبة تنزيل التحديث (٠ لـ١) لما يكون شغّال.
  final double? updateProgress;
  final Future<void> Function() onInstallUpdate;

  void _showFolder(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF14110A),
        title: const Text('مكان الملفات', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('فيديو: ${folders.video}',
                style: const TextStyle(fontSize: 13, color: SafiColors.gold), textDirection: TextDirection.ltr),
            const SizedBox(height: 4),
            Text('صوت: ${folders.audio}',
                style: const TextStyle(fontSize: 13, color: SafiColors.gold), textDirection: TextDirection.ltr),
            const SizedBox(height: 10),
            const Text(
              'الفيديو بيروح Movies/Safi وبيظهر في الجاليري، والصوت بيروح Music/Safi '
              'وبيظهر في تطبيق الموسيقى وفي تطبيق الملفات. '
              'التطبيقات ممنوعة من الكتابة في أي مجلد عشوائي، فالمكانين دول هما المسموح بيهم.',
              style: TextStyle(fontSize: 11.5, height: 1.7, color: SafiColors.muted),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('تمام'),
          ),
        ],
      ),
    );
  }

  /// عدد التنزيلات المتزامنة. من ١ لـ٥، والافتراضي ١.
  void _pickConcurrency(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141615),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('تنزيلات في نفس الوقت',
                    style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ),
            // اتنين بالكتير: كل تنزيل فيه بايثون وffmpeg، وأكتر من كده على
            // جهاز متوسط بيخلّي النظام يقتل التطبيق (ذاكرة).
            for (final value in [1, 2])
              ListTile(
                title: Text('$value', style: const TextStyle(fontSize: 13)),
                // الشرح بس عند الطرفين، عشان القائمة ماتبقاش تكرار.
                subtitle: value == 1
                    ? const Text('واحد ورا التاني',
                        style: TextStyle(fontSize: 10.5, color: SafiColors.muted))
                    : const Text('اتنين في نفس الوقت، وأسرع',
                        style: TextStyle(fontSize: 10.5, color: SafiColors.muted)),
                trailing: value == concurrency
                    ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                    : null,
                onTap: () {
                  onConcurrency(value);
                  Navigator.of(sheetContext).pop();
                },
              ),
          ],
        ),
      ),
    );
  }

  void _pickQuality(BuildContext context) {
    const options = ['1080p', '720p', '480p', '360p'];
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF141615),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 16, 18, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text('الجودة الافتراضية', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800)),
              ),
            ),
            for (final option in options)
              ListTile(
                title: Text(option, style: const TextStyle(fontSize: 13)),
                trailing: option == defaultQuality
                    ? const Icon(Icons.check, size: 18, color: SafiColors.gold)
                    : null,
                onTap: () {
                  onDefaultQuality(option);
                  Navigator.of(sheetContext).pop();
                },
              ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  void _confirmClear(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF14110A),
        title: const Text('مسح السجل؟', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: const Text(
          'هتمسح قائمة التنزيلات من التطبيق. الملفات اللي اتحفظت على الجهاز مش هتتمسح.',
          style: TextStyle(fontSize: 12.5, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onClearHistory();
            },
            child: const Text('امسح', style: TextStyle(color: Color(0xFFFF6B6B))),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.only(bottom: 24),
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('الإعدادات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text(
                appVersion.isEmpty ? 'Safi' : 'Safi $appVersion',
                style: const TextStyle(fontSize: 11, color: SafiColors.muted),
              ),
            ],
          ),
        ),
        _Group(
          title: 'التنزيل',
          children: [
            _ValueRow(
              label: 'مجلد الفيديو',
              value: folders.video,
              onTap: () => _showFolder(context),
            ),
            _ValueRow(
              label: 'مجلد الصوت',
              value: folders.audio,
              onTap: () => _showFolder(context),
            ),
            _ValueRow(
              label: 'الجودة الافتراضية',
              value: defaultQuality,
              onTap: () => _pickQuality(context),
            ),
            _ValueRow(
              label: 'تنزيلات في نفس الوقت',
              value: '$concurrency',
              onTap: () => _pickConcurrency(context),
            ),
            _SwitchRow(label: 'تنزيل على Wi-Fi فقط', value: wifiOnly, onChanged: onWifiOnly),
            _SwitchRow(
              label: 'كشف الروابط في الحافظة',
              hint: 'لما ترجع للتطبيق وفيه رابط منسوخ',
              value: clipboardDetection,
              onChanged: onClipboardDetection,
            ),
          ],
        ),
        _Group(
          title: 'السجل',
          children: [
            _ActionRow(
              label: 'مسح سجل التنزيلات',
              hint: 'بيمسح القائمة من التطبيق، والملفات اللي اتحفظت مابتتمسحش',
              icon: Icons.delete_outline,
              onTap: () => _confirmClear(context),
            ),
          ],
        ),
        _Group(
          title: 'عن التطبيق',
          children: [
            const _ValueRow(label: 'بدون إعلانات ولا تتبع', value: 'دائمًا'),
            // حقيقة عن التطبيق مش إعداد: المواقع المرفوضة قايمة ثابتة،
            // والرفض بيحصل قبل ما الرابط يوصل للمحرك.
            const _ValueRow(
              label: 'صافي بيرفض ٢٨ موقع معروف قبل ما يوصلوا للمحرك، ومابيفحصش محتوى الفيديو.',
              value: '',
            ),
            _EngineRow(engine: engine),
            _EngineUpdateRow(
              version: engineVersion,
              lastUpdate: engineUpdatedAt,
              busy: updatingEngine,
              onUpdate: onUpdateEngine,
            ),
            _UpdateSpotlight(
              token: updateFocusToken,
              child: _UpdateRow(
                appVersion: appVersion,
                status: updateStatus,
                info: updateInfo,
                error: updateError,
                installing: installingUpdate,
                progress: updateProgress,
                installerPending: installerPending,
                onInstall: onInstallUpdate,
                onVersionTap: onOpenAdmin,
                installStage: installStage,
                installError: installError,
                onResumeInstall: onResumeInstall,
              ),
            ),
            // نقطة التواصل: صف واحد هادي، وبيفتح شيت فيه واتساب وتيليجرام.
            // مفيش أي طلب شبكة من التطبيق نفسه.
            _ActionRow(
              label: 'كلّم المطوّر',
              hint: 'سؤال أو اقتراح أو مشكلة؟ ابعتلي.',
              icon: Icons.mail_outline_rounded,
              onTap: () => showContactSheet(context),
            ),
            // بيان الخصوصية في آخر المجموعة: الشاشة بتخلص بالخصوصية وبعدها
            // سطر المصمم.
            _ActionRow(
              label: 'الخصوصية',
              hint: 'إيه اللي بيتحفظ، وإيه اللي بيطلع من الجهاز',
              icon: Icons.shield_outlined,
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const PrivacyScreen()),
              ),
            ),
          ],
        ),
        const CreditBanner(),
      ],
    );
  }
}

class _Group extends StatelessWidget {
  const _Group({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 14, 18, 0),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [SafiColors.glassStrong, SafiColors.glass],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            color: SafiColors.surfaceAlt,
            child: Text(
              title,
              style: const TextStyle(fontSize: 10.5, color: SafiColors.muted, letterSpacing: 0.4),
            ),
          ),
          ...children,
        ],
      ),
    );
  }
}

class _ValueRow extends StatelessWidget {
  const _ValueRow({required this.label, required this.value, this.onTap});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: _body(),
    );
  }

  Widget _body() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(label, style: const TextStyle(fontSize: 12.5))),
          Text(value, style: const TextStyle(fontSize: 11, color: SafiColors.muted)),
          const SizedBox(width: 4),
          const Icon(Icons.chevron_left, size: 16, color: SafiColors.muted),
        ],
      ),
    );
  }
}

/// بتنزل لصف التحديث وتعمل عليه لمحة ذهبية خفيفة بتطفى لوحدها، لما
/// المستخدم يدوس على كارت التحديث في الرئيسية.
class _UpdateSpotlight extends StatefulWidget {
  const _UpdateSpotlight({required this.token, required this.child});

  final int token;
  final Widget child;

  @override
  State<_UpdateSpotlight> createState() => _UpdateSpotlightState();
}

class _UpdateSpotlightState extends State<_UpdateSpotlight> {
  bool _lit = false;

  @override
  void initState() {
    super.initState();
    if (widget.token > 0) {
      // بعد أول إطار، عشان الصف يكون اترسم والـScrollable جاهز.
      WidgetsBinding.instance.addPostFrameCallback((_) => _run());
    }
  }

  @override
  void didUpdateWidget(_UpdateSpotlight oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.token != oldWidget.token) _run();
  }

  Future<void> _run() async {
    if (!mounted) return;
    setState(() => _lit = true);
    await Scrollable.ensureVisible(
      context,
      alignment: 0.5,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
    if (!mounted) return;
    await Future<void>.delayed(const Duration(milliseconds: 1500));
    if (!mounted) return;
    setState(() => _lit = false);
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedContainer(
      duration: const Duration(milliseconds: 650),
      curve: Curves.easeOut,
      decoration: BoxDecoration(
        color: SafiColors.gold.withValues(alpha: _lit ? 0.12 : 0.0),
        border: Border(
          right: BorderSide(
            color: SafiColors.gold.withValues(alpha: _lit ? 0.75 : 0.0),
            width: 2.5,
          ),
        ),
      ),
      child: widget.child,
    );
  }
}

/// صف تحديث التطبيق نفسه.
///
/// أربع حالات واضحة: لسه مافيش فحص، بيفحص، محدّث، أو فيه إصدار جديد بالحجم
/// وزرار تنزيل. ولو الفحص فشل بيقول إنه فشل، مابيدّعيش إن التطبيق محدّث.
class _UpdateRow extends StatelessWidget {
  const _UpdateRow({
    required this.appVersion,
    required this.status,
    required this.info,
    required this.error,
    required this.installing,
    required this.progress,
    this.installerPending = false,
    required this.onInstall,
    this.onVersionTap,
    this.installStage = UpdateInstallStage.idle,
    this.installError,
    this.onResumeInstall,
  });

  final String appVersion;
  final UpdateCheckStatus status;
  final UpdateInfo? info;
  final String? error;
  final bool installing;
  final double? progress;
  final bool installerPending;
  final Future<void> Function() onInstall;

  /// سبع دوسات على سطر الإصدار بتفتح باب صفحة الأدمن (بعد تأكيد قفل الشاشة).
  final VoidCallback? onVersionTap;

  /// المرحلة اللي التثبيت واقف عندها دلوقتي.
  final UpdateInstallStage installStage;
  final String? installError;
  final Future<void> Function()? onResumeInstall;

  /// جملة واحدة بتقول المرحلة الحالية.
  String _stageLine() {
    switch (installStage) {
      case UpdateInstallStage.downloading:
        return 'بيتنزّل دلوقتي. التنزيل بيكمّل لو خرجت من التطبيق.';
      case UpdateInstallStage.permission:
        return 'التطبيق محتاج إذن تثبيت التطبيقات. النسخة نزلت وجاهزة، والسماح بيكمّلها.';
      case UpdateInstallStage.ready:
        return 'النسخة جاهزة للتثبيت.';
      case UpdateInstallStage.failed:
        return installError ?? 'التثبيت وقف. النسخة اللي نزلت محفوظة.';
      case UpdateInstallStage.idle:
        return 'دوسة واحدة: بينزّل ويبدأ التثبيت لوحده.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final checking = status == UpdateCheckStatus.checking;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('تحديث التطبيق', style: TextStyle(fontSize: 12.5))),
              // مفيش زرار «تحقق» هنا: الفحص بيحصل لوحده عند فتح التطبيق،
              // والكارت في الرئيسية هو المدخل للتحديث. السبنر بيبان وقت
              // الفحص التلقائي بس.
              if (checking)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
                ),
            ],
          ),
          const SizedBox(height: 2),
          _SecretTap(
            onUnlock: onVersionTap,
            child: Text(
              appVersion.isEmpty ? 'الإصدار: غير معروف' : 'الإصدار الحالي: \u2066$appVersion\u2069',
              style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
            ),
          ),
          if (status == UpdateCheckStatus.upToDate) ...[
            const SizedBox(height: 6),
            const Row(
              children: [
                Icon(Icons.check_circle_outline, size: 14, color: SafiColors.green),
                SizedBox(width: 5),
                Text('التطبيق محدّث', style: TextStyle(fontSize: 11, color: SafiColors.green)),
              ],
            ),
          ],
          if (status == UpdateCheckStatus.available && info != null) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.fromLTRB(10, 9, 10, 10),
              decoration: BoxDecoration(
                color: SafiColors.goldDim,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: SafiColors.gold.withValues(alpha: 0.24)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'فيه إصدار جديد · \u2066${formatBytes(info!.sizeBytes)}\u2069',
                    style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: SafiColors.gold),
                  ),
                  if (installing) ...[
                    // النسبة الحقيقية من الخدمة، مش شريط وهمي: بتتحرك مع
                    // التنزيل الفعلي في الخلفية.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                        backgroundColor: Colors.white.withValues(alpha: 0.08),
                        valueColor: const AlwaysStoppedAnimation<Color>(SafiColors.gold),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Text(
                          progress == null ? 'بيبدأ…' : '\u2066${(progress! * 100).round()}%\u2069',
                          style: const TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w800,
                            color: SafiColors.gold,
                          ),
                        ),
                        const SizedBox(width: 6),
                        const Expanded(
                          child: Text(
                            'التنزيل بيكمّل لو خرجت من التطبيق',
                            style: TextStyle(fontSize: 10, color: SafiColors.muted),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                  ],
                  // سطر واحد بيقول المرحلة الحقيقية: نزّل، محتاج إذن، جاهز،
                  // أو وقف وليه. مفيش رجوع صامت لحالة «تحديث متاح».
                  //
                  // الملاحظات بتاخد خلفية داكنة جوه الكارت الذهبي، وإلا الأحمر
                  // والأخضر على الذهبي مالهمش تباين يتقرا.
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.only(bottom: 7),
                    padding: installStage == UpdateInstallStage.idle
                        ? EdgeInsets.zero
                        : const EdgeInsets.symmetric(horizontal: 9, vertical: 7),
                    decoration: installStage == UpdateInstallStage.idle
                        ? null
                        : BoxDecoration(
                            color: const Color(0x3D000000),
                            borderRadius: BorderRadius.circular(8),
                          ),
                    child: Text(
                      _stageLine(),
                      style: TextStyle(
                        fontSize: 10.5,
                        height: 1.6,
                        fontWeight: installStage == UpdateInstallStage.idle
                            ? FontWeight.w400
                            : FontWeight.w700,
                        color: switch (installStage) {
                          UpdateInstallStage.failed => const Color(0xFFFFB4B4),
                          UpdateInstallStage.ready => SafiColors.green,
                          UpdateInstallStage.permission => const Color(0xFFFFE1A8),
                          _ => SafiColors.muted,
                        },
                      ),
                    ),
                  ),
                  if (installing || installerPending)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 7),
                      child: Text(
                        'لو ظهرت شاشة فحص من جوجل، دوس «التثبيت بدون فحص».',
                        style: TextStyle(fontSize: 10, height: 1.6, color: SafiColors.muted),
                      ),
                    ),
                  SizedBox(
                    height: 34,
                    child: FilledButton(
                      onPressed: installing
                          ? null
                          : switch (installStage) {
                              UpdateInstallStage.permission ||
                              UpdateInstallStage.ready ||
                              UpdateInstallStage.failed =>
                                () => (onResumeInstall ?? onInstall)(),
                              _ => () => onInstall(),
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: SafiColors.gold,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9)),
                      ),
                      child: Text(
                        installing
                            ? 'بينزل…'
                            : switch (installStage) {
                                UpdateInstallStage.permission => 'افتح الإعدادات',
                                UpdateInstallStage.ready => 'تثبيت',
                                UpdateInstallStage.failed => 'تثبيت',
                                _ => 'تحديث الآن',
                              },
                        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w800),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (status == UpdateCheckStatus.failed) ...[
            const SizedBox(height: 6),
            Text(
              error ?? 'تعذّر التحقق من التحديث.',
              style: const TextStyle(fontSize: 10.5, height: 1.6, color: Color(0xFFFCA5A5)),
            ),
          ],
        ],
      ),
    );
  }
}

/// صف تحديث المحرك: الزرار، والإصدار الحالي، وتاريخ آخر تحديث.
///
/// المكتبة مابتدّيش نسبة تقدّم، فالانتظار غير محدد، وبعد ما تخلص بنعرض
/// الإصدار الجديد.
class _EngineUpdateRow extends StatelessWidget {
  const _EngineUpdateRow({
    required this.version,
    required this.lastUpdate,
    required this.busy,
    required this.onUpdate,
  });

  final String? version;
  final DateTime? lastUpdate;
  final bool busy;
  final Future<void> Function() onUpdate;

  String _date(DateTime value) {
    final local = value.toLocal();
    String two(int number) => number.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} ${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Expanded(child: Text('تحديث المحرك', style: TextStyle(fontSize: 12.5))),
              if (busy)
                const SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
                )
              else
                TextButton(
                  onPressed: () => onUpdate(),
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 32),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  child: const Text('تحديث', style: TextStyle(fontSize: 12, color: SafiColors.gold, fontWeight: FontWeight.w700)),
                ),
            ],
          ),
          // إصدار المحرك وتاريخ آخر تحديث: معلومة للمطوّر، مش للمستخدم.
          if (SafiBuild.developerTools) ...[
            const SizedBox(height: 2),
            Text(
              // \u2066 و\u2069 عزل ثنائي الاتجاه: من غيرهم رقم الإصدار والتاريخ
              // بيتقلبوا في وسط جملة عربية.
              version == null
                  ? 'إصدار yt-dlp: غير معروف'
                  : 'إصدار yt-dlp: \u2066$version\u2069',
              style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
              textDirection: TextDirection.rtl,
            ),
            const SizedBox(height: 2),
            Text(
              lastUpdate == null
                  ? 'ماحصلش تحديث من التطبيق قبل كده'
                  : 'آخر تحديث: \u2066${_date(lastUpdate!)}\u2069',
              style: const TextStyle(fontSize: 10.5, color: SafiColors.muted),
            ),
          ],
          if (busy) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: const BorderRadius.all(Radius.circular(99)),
              child: LinearProgressIndicator(
                minHeight: 2,
                backgroundColor: Colors.white.withValues(alpha: 0.07),
                valueColor: AlwaysStoppedAnimation<Color>(SafiColors.gold),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// صف المحرك: «جاهز» بالأخضر، أو نص الخطأ بالأحمر.
class _EngineRow extends StatelessWidget {
  const _EngineRow({required this.engine});

  final EngineStatus? engine;

  @override
  Widget build(BuildContext context) {
    final pending = engine == null;
    final ok = engine?.ok == true;
    final color = pending ? SafiColors.muted : (ok ? SafiColors.green : SafiColors.red);
    final text = pending ? 'بيفحص…' : (ok ? 'جاهز' : (engine!.error ?? 'فشل'));

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(flex: 3, child: Text('محرك التنزيل', style: const TextStyle(fontSize: 12.5))),
          const SizedBox(width: 8),
          Expanded(
            flex: 5,
            child: Text(
              text,
              textAlign: TextAlign.left,
              style: TextStyle(fontSize: 10.5, height: 1.5, color: color),
            ),
          ),
          const SizedBox(width: 6),
          Padding(
            padding: const EdgeInsets.only(top: 3),
            child: Icon(Icons.circle, size: 8, color: color),
          ),
        ],
      ),
    );
  }
}

class _ActionRow extends StatelessWidget {
  const _ActionRow({
    required this.label,
    required this.hint,
    required this.icon,
    required this.onTap,
  });

  final String label;
  final String hint;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
        decoration: const BoxDecoration(
          border: Border(bottom: BorderSide(color: SafiColors.line)),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: SafiColors.muted),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: const TextStyle(fontSize: 12.5)),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(hint, style: const TextStyle(fontSize: 10, color: SafiColors.muted)),
                  ),
                ],
              ),
            ),
            const Icon(Icons.chevron_left, size: 16, color: SafiColors.muted),
          ],
        ),
      ),
    );
  }
}

class _SwitchRow extends StatelessWidget {
  const _SwitchRow({
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint,
  });

  final String label;
  final String? hint;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 8, 8, 8),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: SafiColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: const TextStyle(fontSize: 12.5)),
                if (hint != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(hint!, style: const TextStyle(fontSize: 10, color: SafiColors.muted)),
                  ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: const Color(0xFF161616),
            activeTrackColor: SafiColors.gold,
            inactiveThumbColor: Colors.white,
            inactiveTrackColor: Colors.white.withValues(alpha: 0.14),
          ),
        ],
      ),
    );
  }
}


/// سبع دوسات على سطر الإصدار = باب صفحة الأدمن.
///
/// مفيش زرار ولا كلمة «أدمن» في الواجهة، فالمستخدم العادي مش هيوصلها
/// بالغلط. والباب نفسه مش هنا: اللي بيفتحها تأكيد قفل الشاشة في أندرويد.
class _SecretTap extends StatefulWidget {
  const _SecretTap({required this.child, this.onUnlock});

  final Widget child;
  final VoidCallback? onUnlock;

  @override
  State<_SecretTap> createState() => _SecretTapState();
}

class _SecretTapState extends State<_SecretTap> {
  static const int _required = 7;
  int _taps = 0;
  DateTime _last = DateTime.fromMillisecondsSinceEpoch(0);

  void _tap() {
    final now = DateTime.now();
    // دوسة بعد وقفة طويلة بتبدأ العد من الأول.
    if (now.difference(_last) > const Duration(seconds: 3)) _taps = 0;
    _last = now;
    _taps++;
    if (_taps >= _required) {
      _taps = 0;
      widget.onUnlock?.call();
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: _tap,
      child: widget.child,
    );
  }
}

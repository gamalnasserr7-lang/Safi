/// شاشة «إعدادات التنزيل»: أربع إعدادات بس، بنفس ألوان التطبيق.
///
/// كل إعداد بيتحفظ أول ما يتغير، والشاشة بترجّع القيمة الجديدة لصاحبها.
library;

import 'package:flutter/material.dart';

import '../models/download_settings.dart';
import '../theme/app_theme.dart';

class DownloadSettingsScreen extends StatefulWidget {
  const DownloadSettingsScreen({
    super.key,
    required this.settings,
    required this.onChanged,
    this.pickFolder,
    this.resetFolder,
  });

  final DownloadSettings settings;
  final ValueChanged<DownloadSettings> onChanged;

  /// اختيار مجلد التنزيل من نظام الملفات. null = الميزة مش متاحة دلوقتي.
  final Future<String?> Function()? pickFolder;

  /// الرجوع للمسار الافتراضي.
  final VoidCallback? resetFolder;

  @override
  State<DownloadSettingsScreen> createState() => _DownloadSettingsScreenState();
}

class _DownloadSettingsScreenState extends State<DownloadSettingsScreen> {
  late DownloadSettings _settings = widget.settings;

  void _apply(DownloadSettings next) {
    setState(() => _settings = next);
    widget.onChanged(next);
  }

  Future<void> _editConcurrency() async {
    var wifi = _settings.maxConcurrentWifi;
    var mobile = _settings.maxConcurrentMobile;
    final saved = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: SafiColors.surface,
          title: const Text(
            'أقصى عدد مهام التنزيل',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _slider(
                key: const ValueKey<String>('concurrency-wifi'),
                label: 'Wi-Fi',
                value: wifi,
                onChanged: (value) => setDialogState(() => wifi = value),
              ),
              const SizedBox(height: 10),
              _slider(
                key: const ValueKey<String>('concurrency-mobile'),
                label: 'بيانات الهاتف المحمول',
                value: mobile,
                onChanged: (value) => setDialogState(() => mobile = value),
              ),
              const SizedBox(height: 12),
              const Text(
                'الافتراضي: تحميلان معًا لسرعة أفضل وتوازن مع الإنترنت.',
                style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
              ),
              const SizedBox(height: 6),
              const Text(
                'ملاحظة: قد يؤدي رفع هذا الرقم إلى إبطاء هاتفك.',
                style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
              ),
            ],
          ),
          actions: [
            TextButton(
              key: const ValueKey<String>('concurrency-cancel'),
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('إلغاء'),
            ),
            TextButton(
              key: const ValueKey<String>('concurrency-ok'),
              onPressed: () => Navigator.of(context).pop(true),
              child: const Text('موافق', style: TextStyle(color: SafiColors.gold)),
            ),
          ],
        ),
      ),
    );
    if (saved != true) return;
    _apply(_settings.copyWith(
      maxConcurrentWifi: wifi,
      maxConcurrentMobile: mobile,
    ));
  }

  Widget _slider({
    required Key key,
    required String label,
    required int value,
    required ValueChanged<int> onChanged,
  }) {
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: const TextStyle(fontSize: 12, color: SafiColors.text),
              ),
            ),
            Text(
              '$value',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: SafiColors.gold,
              ),
            ),
          ],
        ),
        Slider(
          value: value.toDouble(),
          min: 1,
          max: 5,
          divisions: 4,
          activeColor: SafiColors.gold,
          inactiveColor: Colors.white24,
          onChanged: (next) => onChanged(next.round()),
        ),
      ],
    );
  }

  Future<void> _pickSpeed() async {
    var custom = _settings.speedLimitKbps;
    final picked = await showDialog<int>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          backgroundColor: SafiColors.surface,
          title: const Text(
            'حد سرعة التنزيل',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final option in speedLimitOptions)
                    ChoiceChip(
                      key: ValueKey<String>('speed-$option'),
                      label: Text(speedLabelFor(option)),
                      selected: custom == option,
                      selectedColor: SafiColors.gold.withValues(alpha: 0.18),
                      backgroundColor: Colors.white.withValues(alpha: 0.04),
                      labelStyle: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: custom == option
                            ? SafiColors.gold
                            : SafiColors.muted,
                      ),
                      side: BorderSide(
                        color: custom == option
                            ? SafiColors.gold.withValues(alpha: 0.5)
                            : SafiColors.edge,
                      ),
                      onSelected: (_) => setDialogState(() => custom = option),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              // حد مخصص: الرقم بالكيلو، والشاشة بتقول شكله قبل الحفظ.
              TextField(
                key: const ValueKey<String>('speed-custom'),
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 12, color: SafiColors.text),
                decoration: const InputDecoration(
                  labelText: 'حد مخصص (كيلو/ث)',
                  labelStyle: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                ),
                onChanged: (text) {
                  final value = int.tryParse(text.trim());
                  if (value != null && value >= 0 && value <= 200000) {
                    setDialogState(() => custom = value);
                  }
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
            TextButton(
              key: const ValueKey<String>('speed-ok'),
              onPressed: () => Navigator.of(context).pop(custom),
              child: const Text('موافق', style: TextStyle(color: SafiColors.gold)),
            ),
          ],
        ),
      ),
    );
    if (picked == null) return;
    _apply(_settings.copyWith(speedLimitKbps: picked));
  }

  Future<void> _pickFolder() async {
    final picker = widget.pickFolder;
    if (picker == null) return;
    final folder = await picker();
    if (folder == null || folder.trim().isEmpty) return;
    _apply(_settings.copyWith(folder: folder.trim()));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      appBar: AppBar(
        backgroundColor: SafiColors.background,
        title: const Text(
          'إعدادات التنزيل',
          style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(18, 8, 18, 24),
        children: [
          _row(
            key: const ValueKey<String>('settings-folder'),
            title: 'مسار التنزيل',
            value: _settings.folder,
            subtitle: 'الفيديوهات بتفضل في الجاليري، وملفات النص في مجلد '
                'الترجمات إلا لو غيّرته.',
            onTap: widget.pickFolder == null ? null : _pickFolder,
            trailing: widget.resetFolder == null
                ? null
                : TextButton(
                    key: const ValueKey<String>('folder-reset'),
                    onPressed: widget.resetFolder,
                    child: const Text(
                      'الافتراضي',
                      style: TextStyle(fontSize: 11, color: SafiColors.gold),
                    ),
                  ),
          ),
          _row(
            key: const ValueKey<String>('settings-concurrency'),
            title: 'الحد الأقصى لمهام التنزيل',
            value: _settings.concurrencySummary,
            onTap: _editConcurrency,
          ),
          _row(
            key: const ValueKey<String>('settings-speed'),
            title: 'حد سرعة التنزيل',
            value: _settings.speedLimitLabel,
            onTap: _pickSpeed,
          ),
          // مفتاح بيانات الهاتف: ذهبي مليان لما يبقى مفتوح.
          Container(
            key: const ValueKey<String>('settings-mobile'),
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
            decoration: BoxDecoration(
              color: _settings.mobileDataAllowed
                  ? SafiColors.gold.withValues(alpha: 0.10)
                  : SafiColors.surface,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: _settings.mobileDataAllowed
                    ? SafiColors.gold.withValues(alpha: 0.45)
                    : SafiColors.line,
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'التنزيل عبر بيانات الهاتف المحمول',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w800,
                          color: SafiColors.text,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'سيتم تنزيل الوسائط باستخدام بيانات الجوال',
                        style: SafiText.meta,
                      ),
                    ],
                  ),
                ),
                Switch(
                  key: const ValueKey<String>('mobile-switch'),
                  value: _settings.mobileDataAllowed,
                  activeThumbColor: SafiColors.gold,
                  onChanged: (value) =>
                      _apply(_settings.copyWith(mobileDataAllowed: value)),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row({
    required Key key,
    required String title,
    required String value,
    String? subtitle,
    VoidCallback? onTap,
    Widget? trailing,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
        decoration: BoxDecoration(
          color: SafiColors.surface,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: SafiColors.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      color: SafiColors.text,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    value,
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: SafiColors.gold,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 4),
                    Text(subtitle, style: SafiText.meta),
                  ],
                ],
              ),
            ),
            if (trailing != null) trailing,
            if (onTap != null)
              const Icon(
                Icons.chevron_left_rounded,
                size: 20,
                color: SafiColors.muted,
              ),
          ],
        ),
      ),
    );
  }
}

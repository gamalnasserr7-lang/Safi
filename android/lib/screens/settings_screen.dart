import 'package:flutter/material.dart';

import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({
    super.key,
    required this.folder,
    required this.wifiOnly,
    required this.blockSites,
    required this.islamicBackground,
    required this.defaultQuality,
    required this.onWifiOnly,
    required this.onBlockSites,
    required this.onIslamicBackground,
    required this.onDefaultQuality,
    required this.onClearHistory,
    required this.engine,
  });

  final String folder;
  final bool wifiOnly;
  final bool blockSites;
  final bool islamicBackground;
  final String defaultQuality;
  final ValueChanged<bool> onWifiOnly;
  final ValueChanged<bool> onBlockSites;
  final ValueChanged<bool> onIslamicBackground;
  final ValueChanged<String> onDefaultQuality;
  final VoidCallback onClearHistory;
  final EngineStatus? engine;

  void _showFolder(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF14110A),
        title: const Text('مجلد الحفظ', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(folder, style: const TextStyle(fontSize: 13, color: SafiColors.gold), textDirection: TextDirection.ltr),
            const SizedBox(height: 10),
            const Text(
              'الملفات بتتحفظ هنا على ذاكرة الجهاز. '
              'أندرويد بيمنع التطبيقات من الكتابة في أي مجلد عشوائي، '
              'فالتطبيق بيكتب في مجلد التنزيلات المسموح بيه بس، '
              'ومن هناك تقدر تنقل الملف لأي مكان.',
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
              const Text('صافي 0.1.0', style: TextStyle(fontSize: 11, color: SafiColors.muted)),
            ],
          ),
        ),
        _Group(
          title: 'التنزيل',
          children: [
            _ValueRow(
              label: 'مجلد الحفظ',
              value: folder,
              onTap: () => _showFolder(context),
            ),
            _ValueRow(
              label: 'الجودة الافتراضية',
              value: defaultQuality,
              onTap: () => _pickQuality(context),
            ),
            _SwitchRow(label: 'تنزيل على Wi-Fi فقط', value: wifiOnly, onChanged: onWifiOnly),
          ],
        ),
        _Group(
          title: 'المحتوى',
          children: [
            _SwitchRow(
              label: 'حجب المواقع غير اللائقة',
              hint: 'قائمة محلية، من غير فحص للفيديو',
              value: blockSites,
              onChanged: onBlockSites,
            ),
            _SwitchRow(
              label: 'الخلفية الهندسية',
              hint: 'زخرفة إسلامية مرسومة بالكود',
              value: islamicBackground,
              onChanged: onIslamicBackground,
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
            _EngineRow(engine: engine),
            const _ValueRow(label: 'الإصدار', value: '0.1.0'),
          ],
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(18, 14, 18, 0),
          child: Text(
            'صافي مش بيفحص محتوى الفيديو، هو بيرفض مواقع معروفة بس، وكل حاجة بتشتغل على الجهاز.',
            style: TextStyle(fontSize: 10.5, height: 1.7, color: SafiColors.muted),
          ),
        ),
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
        color: const Color(0xF017181A),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: SafiColors.line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            color: const Color(0xFF141517),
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
            inactiveTrackColor: const Color(0xFF33363B),
          ),
        ],
      ),
    );
  }
}

import 'package:flutter/material.dart';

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
  });

  final String folder;
  final bool wifiOnly;
  final bool blockSites;
  final bool islamicBackground;
  final String defaultQuality;
  final ValueChanged<bool> onWifiOnly;
  final ValueChanged<bool> onBlockSites;
  final ValueChanged<bool> onIslamicBackground;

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
            _ValueRow(label: 'مجلد الحفظ', value: folder),
            _ValueRow(label: 'الجودة الافتراضية', value: defaultQuality),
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
        const _Group(
          title: 'عن التطبيق',
          children: [
            _ValueRow(label: 'بدون إعلانات ولا تتبع', value: 'دائمًا'),
            _ValueRow(label: 'محرك التنزيل', value: 'yt-dlp'),
            _ValueRow(label: 'الإصدار', value: '0.1.0'),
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
  const _ValueRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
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

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../models/models.dart';
import '../services/vault_lock.dart';
import '../theme/app_theme.dart';
import '../widgets/download_row.dart';

/// مكتبة الخزنة: نفس شكل مكتبة التنزيلات، بس اللي جوه اتفتح بقفل الشاشة.
///
/// تلات تابات (فيديو / الموسيقى / صورة) بعدّادات، وصفوف فيها الصورة
/// والعنوان والحجم والمدة والثلاث نقط، وشريط عايم فيه تلات أزرار (فيديو /
/// الموسيقى / صورة) وزرار X بيقفل الشريط.
class VaultScreen extends StatefulWidget {
  const VaultScreen({
    super.key,
    required this.lock,
    required this.items,
    required this.onOpen,
    required this.onShare,
    required this.onRestore,
    required this.onDelete,
    required this.onSecuritySettings,
  });

  /// قفل الشاشة: منع لقط الشاشة وهو جوّه الخزنة.
  final VaultLock lock;

  final List<DownloadItem> items;
  final void Function(DownloadItem item) onOpen;
  final void Function(DownloadItem item) onShare;

  /// رجوع الملف للمكتبة والجاليري.
  final void Function(DownloadItem item) onRestore;

  /// حذف نهائي من الجهاز.
  final void Function(DownloadItem item) onDelete;

  /// إعدادات الأمان (قفل الهاتف والبصمة). الباب الوحيد ليها: من جوّه
  /// الخزنة بعد ما القفل يتفتح، فمفيش طريقة توصلها من غير ما تفتح الأول.
  final VoidCallback onSecuritySettings;

  @override
  State<VaultScreen> createState() => _VaultScreenState();
}

class _VaultScreenState extends State<VaultScreen> {
  int _tab = 0;
  bool _stackOpen = true;

  @override
  void initState() {
    super.initState();
    // منع لقط الشاشة وتصويرها (ومعاينة الريسنت) طالما الخزنة مفتوحة.
    unawaited(widget.lock.setSecure(true));
  }

  @override
  void dispose() {
    // الخروج من الخزنة (رجوع أو قفل تلقائي): منع اللقط بيتشال معاها.
    unawaited(widget.lock.setSecure(false));
    super.dispose();
  }

  List<DownloadItem> get _items {
    switch (_tab) {
      case 1:
        return widget.items.where((item) => item.isAudio).toList();
      case 2:
        return <DownloadItem>[];
      default:
        return widget.items.where((item) => !item.isAudio).toList();
    }
  }

  int _count(int tab) {
    switch (tab) {
      case 1:
        return widget.items.where((item) => item.isAudio).length;
      case 2:
        return 0;
      default:
        return widget.items.where((item) => !item.isAudio).length;
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      backgroundColor: SafiColors.background,
      body: SafeArea(
        child: Stack(
          children: <Widget>[
            Column(
              children: <Widget>[
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 18, 6),
                  child: Row(
                    children: <Widget>[
                      IconButton(
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.arrow_forward_rounded),
                        color: SafiColors.text,
                      ),
                      const Text(
                        'الخزنة',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        key: const ValueKey<String>('vault-security'),
                        tooltip: 'إعدادات الأمان',
                        onPressed: widget.onSecuritySettings,
                        icon: const Icon(Icons.lock_outline_rounded, size: 20),
                        color: SafiColors.muted,
                      ),
                    ],
                  ),
                ),
                // الحقيقة مكتوبة للمستخدم بالحرف: اللي يعرف قفل التليفون
                // يقدر يفتح الخزنة، والملفات محفوظة في التطبيق من غير
                // تشفير ملفات مستقل.
                Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 18, 10),
                  child: Text(
                    'تُفتح الخزنة بقفل الهاتف أو البصمة وتُحفظ الملفات داخل '
                    'التطبيق بعيدًا عن المعرض (بدون تشفير ملفات مستقل).',
                    textAlign: TextAlign.right,
                    style: SafiText.meta.copyWith(fontSize: 10.5, height: 1.6),
                  ),
                ),
                Row(
                  children: <Widget>[
                    _Tab(
                      label: 'فيديو',
                      count: _count(0),
                      selected: _tab == 0,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    _Tab(
                      label: 'الموسيقى',
                      count: _count(1),
                      selected: _tab == 1,
                      onTap: () => setState(() => _tab = 1),
                    ),
                    _Tab(
                      label: 'صورة',
                      count: _count(2),
                      selected: _tab == 2,
                      onTap: () => setState(() => _tab = 2),
                    ),
                  ],
                ),
                const Divider(height: 1, color: SafiColors.edge),
                Expanded(
                  child: items.isEmpty
                      ? Center(
                          child: Text(
                            'مفيش حاجة في الخزنة لسه',
                            style: SafiText.meta.copyWith(fontSize: 12.5),
                          ),
                        )
                      : ListView(
                          padding: const EdgeInsets.only(bottom: 140),
                          children: <Widget>[
                            for (final item in items)
                              DownloadRow(
                                item: item,
                                onOpen: () => widget.onOpen(item),
                                onRemove: () => widget.onRestore(item),
                                onActions: () => _actions(item),
                              ),
                          ],
                        ),
                ),
              ],
            ),
            // الشريط العايم: تلات أزرار، وX بيقفلهم.
            Positioned(
              left: 16,
              bottom: 18,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  if (_stackOpen) ...<Widget>[
                    _Pill(
                      label: 'فيديو',
                      icon: Icons.ondemand_video_outlined,
                      onTap: () => setState(() => _tab = 0),
                    ),
                    const SizedBox(height: 10),
                    _Pill(
                      label: 'الموسيقى',
                      icon: Icons.music_note_rounded,
                      onTap: () => setState(() => _tab = 1),
                    ),
                    const SizedBox(height: 10),
                    _Pill(
                      label: 'صورة',
                      icon: Icons.image_outlined,
                      onTap: () => setState(() => _tab = 2),
                    ),
                    const SizedBox(height: 10),
                  ],
                  InkWell(
                    onTap: () => setState(() => _stackOpen = !_stackOpen),
                    customBorder: const CircleBorder(),
                    child: Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.10),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        _stackOpen ? Icons.close_rounded : Icons.add_rounded,
                        color: SafiColors.text,
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _actions(DownloadItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: SafiColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            ListTile(
              leading: const Icon(Icons.lock_open_rounded, size: 19),
              title: const Text(
                'رجّع للمكتبة',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                widget.onRestore(item);
              },
            ),
            ListTile(
              leading: const Icon(
                Icons.delete_outline_rounded,
                size: 19,
                color: SafiColors.red,
              ),
              title: const Text(
                'حذف من الجهاز',
                style: TextStyle(fontSize: 13.5, color: SafiColors.red),
              ),
              onTap: () {
                Navigator.of(sheetContext).pop();
                widget.onDelete(item);
              },
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }
}

class _Tab extends StatelessWidget {
  const _Tab({
    required this.label,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            children: <Widget>[
              Text(
                '$label $count',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? SafiColors.text : SafiColors.muted,
                ),
              ),
              const SizedBox(height: 8),
              Container(
                height: 2,
                width: 46,
                color: selected ? SafiColors.gold : Colors.transparent,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Pill extends StatelessWidget {
  const _Pill({required this.label, required this.icon, required this.onTap});

  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(24),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
        decoration: BoxDecoration(
          color: SafiColors.gold,
          borderRadius: BorderRadius.circular(24),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: Colors.black,
              ),
            ),
            const SizedBox(width: 10),
            Icon(icon, size: 17, color: Colors.black),
          ],
        ),
      ),
    );
  }
}

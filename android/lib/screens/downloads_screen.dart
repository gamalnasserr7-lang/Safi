import 'package:flutter/material.dart';

import '../models/models.dart';
import '../services/ytdlp_service.dart';
import '../theme/app_theme.dart';
import '../widgets/download_row.dart';

class DownloadsScreen extends StatefulWidget {
  const DownloadsScreen({
    super.key,
    required this.folders,
    required this.items,
    required this.onCancel,
    required this.onRemove,
    required this.onRetry,
    required this.onOpen,
    required this.onShare,
    required this.onOpenFolder,
    required this.onPause,
    required this.onResume,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.canMoveUp,
    required this.canMoveDown,
  });

  final SaveFolders folders;
  final List<DownloadItem> items;
  final ValueChanged<DownloadItem> onCancel;
  final ValueChanged<DownloadItem> onRemove;
  final ValueChanged<DownloadItem> onRetry;
  final ValueChanged<DownloadItem> onOpen;
  final ValueChanged<DownloadItem> onShare;
  final ValueChanged<DownloadItem> onOpenFolder;
  final ValueChanged<DownloadItem> onPause;
  final ValueChanged<DownloadItem> onResume;
  final ValueChanged<DownloadItem> onMoveUp;
  final ValueChanged<DownloadItem> onMoveDown;
  final bool Function(DownloadItem item) canMoveUp;
  final bool Function(DownloadItem item) canMoveDown;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  int _filter = 0;

  @override
  Widget build(BuildContext context) {
    final items = switch (_filter) {
      1 => widget.items.where((item) => item.isLive).toList(),
      2 => widget.items.where((item) => item.phase == DownloadPhase.done).toList(),
      _ => widget.items,
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 6),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('التنزيلات', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              Text('${widget.items.length} عناصر', style: const TextStyle(fontSize: 11, color: SafiColors.muted)),
            ],
          ),
        ),
        SizedBox(
          height: 34,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 18),
            children: [
              for (var i = 0; i < 3; i++)
                Padding(
                  padding: const EdgeInsets.only(left: 8),
                  child: InkWell(
                    onTap: () => setState(() => _filter = i),
                    borderRadius: BorderRadius.circular(99),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: _filter == i ? SafiColors.goldDim : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: _filter == i ? const Color(0x80FFC61A) : SafiColors.line,
                        ),
                      ),
                      child: Text(
                        ['الكل', 'قيد التنزيل', 'مكتمل'][i],
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: _filter == i ? FontWeight.w700 : FontWeight.w400,
                          color: _filter == i ? SafiColors.gold : SafiColors.muted,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        Expanded(
          child: items.isEmpty
              ? const _EmptyDownloads()
              : ListView(
                  padding: const EdgeInsets.only(bottom: 18),
                  children: [
                    for (final item in items)
                      DownloadRow(
                        item: item,
                        onCancel: () => widget.onCancel(item),
                        onRemove: () => widget.onRemove(item),
                        onRetry: () => widget.onRetry(item),
                        onOpen: () => widget.onOpen(item),
                        onShare: () => widget.onShare(item),
                        onOpenFolder: () => widget.onOpenFolder(item),
                        onPause: () => widget.onPause(item),
                        onResume: () => widget.onResume(item),
                        onMoveUp: widget.canMoveUp(item) ? () => widget.onMoveUp(item) : null,
                        onMoveDown: widget.canMoveDown(item) ? () => widget.onMoveDown(item) : null,
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                      child: Text(
                        'الملفات اللي خلصت: الفيديو في ${widget.folders.video} وبيظهر في الجاليري، '
                        'والصوت في ${widget.folders.audio} وبيظهر في تطبيق الموسيقى وفي الملفات. '
                        '«إلغاء» بيوقف التنزيل الشغّال، و«حذف» بيشيل العنصر من القائمة بس. '
                        'مفيش أي حاجة بتترفع لأي سيرفر.',
                        style: const TextStyle(fontSize: 10.5, height: 1.7, color: SafiColors.muted),
                      ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _EmptyDownloads extends StatelessWidget {
  const _EmptyDownloads();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: const [
          Icon(Icons.download_done_outlined, size: 40, color: SafiColors.gold),
          SizedBox(height: 12),
          Text('مفيش تنزيلات لسه', style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700)),
          SizedBox(height: 6),
          Text(
            'الصق رابط في الرئيسية، اختار الجودة، وهتلاقيه هنا.',
            style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
          ),
        ],
      ),
    );
  }
}

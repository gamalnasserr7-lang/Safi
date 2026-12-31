import 'package:flutter/material.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/download_counts.dart';
import '../services/media_deleter.dart';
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
    required this.onOpenSubtitle,
    this.onOverrideNetwork,
    required this.onOpenTranscript,
    required this.onShield,
    required this.onShare,
    required this.onOpenFolder,
    required this.onPause,
    required this.onResume,
    required this.onMoveUp,
    required this.onMoveDown,
    required this.onSubtitle,
    required this.canMoveUp,
    required this.canMoveDown,
    required this.onOpenTranscriptsFolder,
  });

  final SaveFolders folders;
  final List<DownloadItem> items;
  final ValueChanged<DownloadItem> onCancel;
  final ValueChanged<DownloadItem> onRemove;
  final ValueChanged<DownloadItem> onRetry;
  final ValueChanged<DownloadItem> onOpen;

  /// فتح ملف الترجمة اللي نزل مع الفيديو.
  final ValueChanged<DownloadItem> onOpenSubtitle;

  /// تجاوز منع بيانات الهاتف لصف واحد (زرار «نزّل دلوقتي»).
  final ValueChanged<DownloadItem>? onOverrideNetwork;

  /// فتح النص الكامل (الترجمة + الأصل) في شاشة قراءة.
  final ValueChanged<DownloadItem> onOpenTranscript;

  /// الدرع: تسليم الملف للتطبيق المساعد. مابيتعرضش على كارت نص.
  final ValueChanged<DownloadItem> onShield;
  final ValueChanged<DownloadItem> onShare;
  final ValueChanged<DownloadItem> onOpenFolder;

  /// فتح مجلد الترجمات (Documents/Safi/الترجمات) على طول.
  final VoidCallback onOpenTranscriptsFolder;
  final ValueChanged<DownloadItem> onPause;
  final ValueChanged<DownloadItem> onResume;
  final ValueChanged<DownloadItem> onMoveUp;
  final ValueChanged<DownloadItem> onMoveDown;

  /// جلب ترجمة لملف نزل خلاص.
  final ValueChanged<DownloadItem> onSubtitle;
  final bool Function(DownloadItem item) canMoveUp;
  final bool Function(DownloadItem item) canMoveDown;

  @override
  State<DownloadsScreen> createState() => _DownloadsScreenState();
}

class _DownloadsScreenState extends State<DownloadsScreen> {
  /// 0 الكل · 1 شغّال · 2 تم · 3 فشل
  int _filter = 0;
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(message, style: const TextStyle(fontSize: 12.5)),
        behavior: SnackBarBehavior.floating,
        backgroundColor: const Color(0xFF1B1E23),
      ),
    );
  }

  /// حذف الملف من الجهاز فعلًا، بعد تأكيد. مش إزالة من القائمة.
  Future<void> _deleteFile(DownloadItem item) async {
    final path = item.savedPath;
    if (path == null || path.isEmpty) {
      _snack('مفيش مسار محفوظ للملف ده.');
      return;
    }
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF17140E),
        title: const Text('حذف الملف من الجهاز؟',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
        content: const Text(
          'الملف هيتشال من الجهاز خالص، ومش هيرجع تاني.',
          style: TextStyle(fontSize: 12.5, height: 1.7),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('احذف',
                style: TextStyle(color: Color(0xFFFF6B6B), fontWeight: FontWeight.w800)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final result = await MediaDeleter.delete(path);
    if (!mounted) return;
    switch (result) {
      case 'deleted':
        widget.onRemove(item);
        _snack('اتحذف الملف من الجهاز.');
      case 'missing':
        widget.onRemove(item);
        _snack('الملف مش موجود على الجهاز أصلًا، شيلته من القائمة.');
      case 'denied':
        _snack('مش قادر أمسح الملف: الصلاحية مرفوضة.');
      default:
        _snack('تعذّر حذف الملف. جرّب من مدير الملفات.');
    }
  }

  /// فلتر واحد لكل تاب، عشان العدّاد والقائمة يستخدموا نفس الشرط بالظبط.
  /// نفس تصنيف العدّاد بالحرف (bucketOf)، فالصف بيظهر في تاب واحد بس
  /// والعدّاد بيساوي اللي تحته.
  bool _matchesFilter(DownloadItem item) => switch (_filter) {
        1 => bucketOf(item) == DownloadBucket.live,
        2 => bucketOf(item) == DownloadBucket.done,
        3 => bucketOf(item) == DownloadBucket.failed,
        4 => bucketOf(item) == DownloadBucket.stopped,
        _ => true,
      };

  /// بحث بسيط بالاسم: مش فارق كابيتال ولا مسافات زيادة.
  bool _matchesQuery(DownloadItem item) {
    final query = _query.trim().toLowerCase();
    if (query.isEmpty) return true;
    if (item.title.toLowerCase().contains(query)) return true;
    return item.label.toLowerCase().contains(query);
  }

  @override
  Widget build(BuildContext context) {
    // العدّاد لازم يطابق اللي تحته: «الكل 14» وفوقه 0+12+1=13 كان بيخلّي
    // المستخدم يشك في القايمة. الحالات اللي مالهاش شريحة (متوقف مؤقتًا،
    // ملغي) بقت شريحة خامسة بتظهر بس لما يكون فيها حاجة.
    // العدّادات في مكان واحد قابل للاختبار: services/download_counts.dart.
    final counts = downloadCounts(widget.items);
    final items = widget.items
        .where((item) => _matchesFilter(item) && _matchesQuery(item))
        .toList();

    final live = widget.items.where((item) => item.isActive).length;
    final waiting = widget.items.where((item) => item.isQueued).length;

    return SafiBackground(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 2),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                // على الخط الكبير العنوان بيتقصّر بدل ما يزحم العدّاد.
                const Flexible(
                  child: Text(
                    'التنزيلات',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                ),
                const SizedBox(width: 8),
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Text(
                    arabicDigits('${widget.items.length}'),
                    style: SafiText.label.copyWith(color: SafiColors.gold),
                  ),
                ),
                if (live > 0 || waiting > 0)
                  Expanded(
                    child: Text(
                      '${arabicDigits('$live')} شغّال · ${arabicDigits('$waiting')} مستني',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.left,
                      style: SafiText.label,
                    ),
                  )
                else
                  const Spacer(),
                // فتح مجلد الترجمات من غير ما تدوّر على ملف: مكانه ثابت
                // ومكتوب في السطر ده.
                TextButton.icon(
                  key: const ValueKey<String>('open-transcripts-folder'),
                  onPressed: widget.onOpenTranscriptsFolder,
                  style: TextButton.styleFrom(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(0, 28),
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    textStyle: const TextStyle(
                      fontFamily: 'Noto Sans Arabic',
                      fontFamilyFallback: kFontFallback,
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(
                    Icons.folder_special_rounded,
                    size: 15,
                    color: SafiColors.gold,
                  ),
                  label: const Text('الترجمات'),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
            child: Container(
              height: 38,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.05),
                borderRadius: BorderRadius.circular(SafiRadius.chip),
                border: Border.all(color: SafiColors.edge),
              ),
              child: Row(
                children: [
                  const Icon(Icons.search_rounded, size: 17, color: SafiColors.muted),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _search,
                      onChanged: (value) => setState(() => _query = value),
                      textInputAction: TextInputAction.search,
                      style: const TextStyle(fontSize: 12.5, color: SafiColors.text),
                      decoration: const InputDecoration(
                        isDense: true,
                        border: InputBorder.none,
                        hintText: 'دوّر باسم الملف',
                        hintStyle: TextStyle(fontSize: 12, color: Color(0xFF6B7078)),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  if (_query.isNotEmpty)
                    GestureDetector(
                      onTap: () {
                        _search.clear();
                        setState(() => _query = '');
                      },
                      behavior: HitTestBehavior.opaque,
                      child: const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                        child: Icon(Icons.close_rounded, size: 15, color: SafiColors.muted),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 34,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              children: [
                for (var i = 0; i < 5; i++)
                  // الشريحة الخامسة (متوقف/ملغي) بتظهر بس لما يكون فيها حاجة.
                  if (i < 4 || counts.stopped > 0)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: InkWell(
                      onTap: () => setState(() => _filter = i),
                      borderRadius: BorderRadius.circular(SafiRadius.chip),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _filter == i
                              ? SafiColors.gold.withValues(alpha: 0.16)
                              : Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(SafiRadius.chip),
                          border: Border.all(
                            color: _filter == i
                                ? SafiColors.gold.withValues(alpha: 0.5)
                                : SafiColors.edge,
                          ),
                        ),
                        child: Row(
                          children: [
                            Text(
                              ['الكل', 'شغّال', 'تم', 'فشل', 'متوقف'][i],
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: _filter == i ? SafiColors.gold : SafiColors.muted,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              arabicDigits('${counts.chips[i]}'),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w800,
                                color: _filter == i
                                    ? SafiColors.gold.withValues(alpha: 0.85)
                                    : SafiColors.muted.withValues(alpha: 0.7),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Expanded(
            child: items.isEmpty
                ? Center(
                    child: _query.trim().isEmpty
                        ? _EmptyState(
                            icon: _filter == 2
                                ? Icons.download_done_rounded
                                : _filter == 3
                                    ? Icons.error_outline_rounded
                                    : Icons.download_rounded,
                            title: _filter == 0
                                ? 'مفيش تنزيلات لسه'
                                : _filter == 1
                                    ? 'مفيش حاجة شغالة دلوقتي'
                                    : _filter == 2
                                        ? 'مفيش ملفات خلصت لسه'
                                        : 'مفيش تنزيلات فشلت',
                            body: 'الصق رابط في الرئيسية، اختار الجودة، وهتلاقيه هنا.',
                          )
                        : _EmptyState(
                            icon: Icons.search_off_rounded,
                            title: 'مفيش نتايج لـ«$_query»',
                            body: 'جرّب جزء من الاسم، أو امسح البحث تشوف كل حاجة.',
                          ),
                  )
                : ListView(
                    padding: const EdgeInsets.only(bottom: 18),
                    children: [
                      for (final item in items)
                        // كل صف في طبقة رسم لوحده ومفتاح ثابت: نبضة تقدّم
                        // واحدة كانت بتعيد رسم كل الصفوف على الشاشة، والصور
                        // والأشرطة كلها معاها. المفتاح بيثبّت الصف فإعادة
                        // البناء ماتلمسش حالة أبنائه.
                        RepaintBoundary(
                          key: ValueKey<String>('download-${item.id}'),
                          child: DownloadRow(
                          item: item,
                          onCancel: () => widget.onCancel(item),
                          onRemove: () => widget.onRemove(item),
                          onRetry: () => widget.onRetry(item),
                          onOpen: () => widget.onOpen(item),
                          onOpenSubtitle: () => widget.onOpenSubtitle(item),
                          onOverrideNetwork: widget.onOverrideNetwork == null
                              ? null
                              : () => widget.onOverrideNetwork!(item),
                          onOpenTranscript: () => widget.onOpenTranscript(item),
                          onShield: () => widget.onShield(item),
                          onShare: () => widget.onShare(item),
                          onOpenFolder: () => widget.onOpenFolder(item),
                          onPause: () => widget.onPause(item),
                          onResume: () => widget.onResume(item),
                          onMoveUp: widget.canMoveUp(item) ? () => widget.onMoveUp(item) : null,
                          onMoveDown: widget.canMoveDown(item) ? () => widget.onMoveDown(item) : null,
                          onDetails: () => _showDetails(item),
                          // الملف على القرص هو الدليل، مش المسار: صف
                          // كان بيخفي الزرار ويقول «معاها» وملف مش موجود.
                          onSubtitle: !item.subtitleOnDisk &&
                                  item.subtitleTracks.isNotEmpty
                              ? () => widget.onSubtitle(item)
                              : null,
                        ),
                        ),
                      // الشرح ده بيتشال وقت البحث عشان النتيجة تبان على طول.
                      if (_query.trim().isEmpty)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 16, 18, 0),
                        child: Text(
                          'الفيديو في ${widget.folders.video} والصوت في ${widget.folders.audio}، '
                          'وبيظهروا في الجاليري والموسيقى. مفيش أي حاجة بتترفع لأي سيرفر.',
                          style: SafiText.meta.copyWith(fontSize: 10.5, height: 1.7),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
  /// شيت تفاصيل العنصر: الجودة والحجم والمكان، والإجراءات اللي تخصه.
  void _showDetails(DownloadItem item) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => _DetailsSheet(
        item: item,
        onOpen: item.phase == DownloadPhase.done ? () => widget.onOpen(item) : null,
        onShare: item.phase == DownloadPhase.done ? () => widget.onShare(item) : null,
        onOpenFolder: item.phase == DownloadPhase.done ? () => widget.onOpenFolder(item) : null,
        onRetry: item.phase == DownloadPhase.failed || item.phase == DownloadPhase.cancelled
            ? () => widget.onRetry(item)
            : null,
        onRemove: () => widget.onRemove(item),
        onDelete: item.phase == DownloadPhase.done ? () => _deleteFile(item) : null,
      ),
    );
  }
}

/// شاشة فاضية: أيقونة، سطر يشرح الحالة، وجملة تقول الخطوة الجاية.
class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.icon, required this.title, required this.body});

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(26, 40, 26, 30),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 58,
            height: 58,
            decoration: BoxDecoration(
              color: SafiColors.gold.withValues(alpha: 0.10),
              shape: BoxShape.circle,
              border: Border.all(color: SafiColors.gold.withValues(alpha: 0.22)),
            ),
            child: Icon(icon, size: 26, color: SafiColors.gold),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: SafiText.section),
          const SizedBox(height: 8),
          Text(body, textAlign: TextAlign.center, style: SafiText.meta.copyWith(height: 1.7)),
        ],
      ),
    );
  }
}

/// شيت تفاصيل التنزيل.
///
/// بيعرض اللي المستخدم عايز يعرفه بعد ما ينزّل: الجودة، الحجم، المكان، والحالة.
/// والإجراءات اللي تنفع للحالة دي بس: فتح/مشاركة/فتح المجلد للملف اللي خلص،
/// إعادة المحاولة للفاشل، وإزالة من القائمة في كل الأحوال.
class _DetailsSheet extends StatelessWidget {
  const _DetailsSheet({
    required this.item,
    required this.onOpen,
    required this.onShare,
    required this.onOpenFolder,
    required this.onRetry,
    required this.onRemove,
    this.onDelete,
  });

  final DownloadItem item;
  final VoidCallback? onOpen;
  final VoidCallback? onShare;
  final VoidCallback? onOpenFolder;
  final VoidCallback? onRetry;
  final VoidCallback onRemove;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final done = item.phase == DownloadPhase.done;
    final (stateText, stateColor) = switch (item.phase) {
      DownloadPhase.queued => ('في الانتظار', SafiColors.muted),
      DownloadPhase.running => ('بينزل', SafiColors.gold),
      DownloadPhase.paused => ('متوقف مؤقتًا', SafiColors.gold),
      DownloadPhase.done => ('تم', SafiColors.green),
      DownloadPhase.failed => ('فشل', SafiColors.red),
      DownloadPhase.cancelled => ('ملغي', SafiColors.muted),
    };
    final path = item.savedPath;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF17140E), Color(0xFF0B0C0E)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.vertical(top: Radius.circular(26)),
        border: Border.fromBorderSide(BorderSide(color: SafiColors.edge)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(18, 10, 18, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(item.title, maxLines: 2, overflow: TextOverflow.ellipsis, style: SafiText.cardTitle),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: stateColor.withValues(alpha: 0.14),
                      borderRadius: BorderRadius.circular(SafiRadius.chip),
                    ),
                    child: Text(
                      stateText,
                      style: TextStyle(fontSize: 10, fontWeight: FontWeight.w800, color: stateColor),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _InfoRow(label: 'الجودة', value: item.label),
              _InfoRow(
                label: 'الحجم',
                value: item.expectedBytes != null && item.expectedBytes! > 0
                    ? formatBytes(item.expectedBytes)
                    : (done ? 'اتحفظ على الجهاز' : 'لسه مش معروف'),
              ),
              _InfoRow(label: 'النوع', value: item.isAudio ? 'صوت' : 'فيديو'),
              if (item.phase == DownloadPhase.running || item.isPaused)
                _InfoRow(label: 'وصل', value: '${item.percent.toStringAsFixed(0)}%'),
              _InfoRow(
                label: 'المكان',
                value: path == null || path.isEmpty ? 'لسه ماتحفظش' : path,
                ltr: path != null && path.isNotEmpty,
              ),
              const SizedBox(height: 14),
              if (done) ...[
                Row(
                  children: [
                    Expanded(
                      child: _SheetButton(
                        label: 'فتح',
                        icon: Icons.play_arrow_rounded,
                        primary: true,
                        onTap: onOpen,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SheetButton(label: 'مشاركة', icon: Icons.ios_share, onTap: onShare),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _SheetButton(label: 'المجلد', icon: Icons.folder_open, onTap: onOpenFolder),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
              ],
              if (onRetry != null) ...[
                _SheetButton(
                  label: 'إعادة المحاولة',
                  icon: Icons.refresh_rounded,
                  primary: true,
                  onTap: onRetry,
                  wide: true,
                ),
                const SizedBox(height: 8),
              ],
              if (onDelete != null) ...[
                _SheetButton(
                  label: 'حذف الملف من الجهاز',
                  icon: Icons.delete_forever_rounded,
                  danger: true,
                  onTap: () {
                    Navigator.of(context).pop();
                    onDelete!();
                  },
                  wide: true,
                ),
                const SizedBox(height: 8),
              ],
              _SheetButton(
                label: 'إزالة من القائمة',
                icon: Icons.playlist_remove_rounded,
                onTap: () {
                  Navigator.of(context).pop();
                  onRemove();
                },
                wide: true,
              ),
              const SizedBox(height: 10),
              Text(
                onDelete == null
                    ? 'الإزالة بتشيل العنصر من القائمة بس. الملف نفسه بيفضل على الجهاز في مجلده.'
                    : '«حذف الملف» بيمسحه من الجهاز خالص. «إزالة من القائمة» بتشيله من القائمة بس والملف بيفضل في مجلده.',
                textAlign: TextAlign.center,
                style: SafiText.meta.copyWith(fontSize: 10),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// سطر «اسم : قيمة» في شيت التفاصيل.
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value, this.ltr = false});

  final String label;
  final String value;

  /// المسارات والأرقام الإنجليزية بتتعرض من الشمال لليمين عشان تتقرأ صح.
  final bool ltr;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 62,
            child: Text(label, style: SafiText.meta.copyWith(fontSize: 11)),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              value,
              textDirection: ltr ? TextDirection.ltr : TextDirection.rtl,
              textAlign: ltr ? TextAlign.left : TextAlign.right,
              style: const TextStyle(fontSize: 11.5, height: 1.5, color: SafiColors.text),
            ),
          ),
        ],
      ),
    );
  }
}

/// زرار داخل شيت التفاصيل: أساسي ذهبي، أو ثانوي بإطار، أو خطر بلون أحمر.
class _SheetButton extends StatelessWidget {
  const _SheetButton({
    required this.label,
    required this.icon,
    this.onTap,
    this.primary = false,
    this.danger = false,
    this.wide = false,
  });

  final String label;
  final IconData icon;
  final VoidCallback? onTap;
  final bool primary;
  final bool danger;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    final enabled = onTap != null;
    final Color background;
    final Color foreground;
    final Color border;
    if (primary) {
      background = SafiColors.gold;
      foreground = const Color(0xFF14100A);
      border = SafiColors.gold;
    } else if (danger) {
      background = const Color(0x1FF87171);
      foreground = const Color(0xFFFCA5A5);
      border = const Color(0x40F87171);
    } else {
      background = Colors.white.withValues(alpha: 0.05);
      foreground = SafiColors.text;
      border = SafiColors.edge;
    }
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(SafiRadius.small),
      child: Container(
        height: 42,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: enabled ? background : background.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(SafiRadius.small),
          border: Border.all(color: border),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: enabled ? foreground : foreground.withValues(alpha: 0.5)),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: enabled ? foreground : foreground.withValues(alpha: 0.5),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

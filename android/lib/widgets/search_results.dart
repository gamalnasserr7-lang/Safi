import 'package:material_ui/material_ui.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/title_clean.dart';
import '../theme/app_theme.dart';

/// نتائج البحث: كل صف فيه الصورة الكبيرة، والعنوان، والقناة، والمشاهدات،
/// والمدة، وزرار تنزيل على الشمال — عشان المستخدم ينزّل من غير ما يفتح حاجة.
///
/// الدوسة على الصف نفسه بتشغّل الفيديو على طول (نفس مسار علامة التشغيل في
/// الكارت)، وزرار التنزيل هو اللي بيفتح شيت الجودة.
class SearchResultsList extends StatelessWidget {
  const SearchResultsList({
    super.key,
    required this.results,
    required this.onPick,
    required this.onDownload,
    this.busyId,
    this.selectedIds = const <String>{},
    this.selecting = false,
    this.onToggleSelect,
    this.onEnterSelection,
    this.onLoadMore,
    this.loadingMore = false,
    this.resultsDone = false,
  });

  final List<SearchResult> results;
  final ValueChanged<SearchResult> onPick;
  final ValueChanged<SearchResult> onDownload;

  /// النتيجة اللي بيتقرا بياناتها دلوقتي، عشان زرارها يبان مشغول بصدق.
  final String? busyId;

  /// الاختيار المتعدد: النتائج المختارة، وهل إحنا في وضع الاختيار.
  /// الدوس العادي بيفضل تشغيل زي ما هو، والاختيار بيبدأ من الدوسة الطويلة.
  final Set<String> selectedIds;
  final bool selecting;
  final ValueChanged<SearchResult>? onToggleSelect;
  final ValueChanged<SearchResult>? onEnterSelection;

  /// بيتنادى لما آخر القايمة يبان: نفس البحث بنافذة أكبر.
  final VoidCallback? onLoadMore;
  final bool loadingMore;
  final bool resultsDone;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 2),
          child: Align(
            alignment: Alignment.centerRight,
            child: Text(
              '${results.length} نتيجة',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SafiColors.muted),
            ),
          ),
        ),
        for (final result in results)
          // كل صف في طبقة رسم لوحده: السكرول بيحرّك الطبقات بدل ما يعيد
          // رسم الصور والنصوص كلها في كل فريم. والمفتاح بيثبّت العنصر عشان
          // إعادة البناء ماتعملش resolve جديد للصورة.
          RepaintBoundary(
            key: ValueKey<String>('result-${result.id}'),
            child: _ResultRow(
            result: result,
            busy: busyId == result.id,
            selected: selectedIds.contains(result.id),
            selecting: selecting,
            onTap: () => selecting
                ? onToggleSelect?.call(result)
                : onPick(result),
            onLongPress: () => onEnterSelection?.call(result),
            onDownload: () => onDownload(result),
            ),
          ),
        _LoadMoreFooter(
          onLoadMore: onLoadMore,
          loading: loadingMore,
          done: resultsDone,
        ),
      ],
    );
  }
}

/// شريط وضع الاختيار فوق نتائج البحث: العدّاد، وزرار تنزيل واحد للمختار،
/// وطريقة واضحة للخروج من الوضع.
class SearchSelectionBar extends StatelessWidget {
  const SearchSelectionBar({
    super.key,
    required this.count,
    required this.onDownload,
    required this.onCancel,
    this.total = 0,
    this.onSelectAll,
  });

  final int count;
  final VoidCallback? onDownload;
  final VoidCallback? onCancel;

  /// عدد النتائج الظاهرة دلوقتي: منه بنعرف «الكل» اتحدد ولا لسه.
  final int total;

  /// تحديد كل النتائج الظاهرة مرة واحدة.
  final VoidCallback? onSelectAll;

  /// زرارين صغيرين على نفس السطر: الشريط بيفضل سطر واحد على أضيق شاشة.
  static final ButtonStyle _barButtonStyle = TextButton.styleFrom(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    minimumSize: const Size(0, 30),
    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    textStyle: const TextStyle(
      fontSize: 12,
      fontWeight: FontWeight.w800,
      fontFamily: 'Noto Sans Arabic',
      fontFamilyFallback: kFontFallback,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: SafiColors.gold.withValues(alpha: 0.10),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.28)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                '$count محددين',
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                  color: SafiColors.text,
                ),
              ),
            ),
            // «تحميل الكل»: تحديد كل النتائج الظاهرة بدل ما المستخدم يدوس
            // صف صف. بيختفي لما الكل متحدد خلاص (مالوش معنى ساعتها).
            if (onSelectAll != null && total > 0 && count < total)
              TextButton(
                onPressed: onSelectAll,
                style: _barButtonStyle,
                child: const Text('تحميل الكل'),
              ),
            TextButton(
              onPressed: count == 0 ? null : onDownload,
              style: _barButtonStyle,
              child: Text(count == 0 ? 'تنزيل' : 'تنزيل ($count)'),
            ),
            TextButton(
              onPressed: onCancel,
              style: _barButtonStyle,
              child: const Text('إلغاء'),
            ),
          ],
        ),
      ),
    );
  }
}

/// علامة تشغيل صغيرة على صورة النتيجة: دايرة غامقة وعلامة دهب.
class _RowPlayMark extends StatelessWidget {
  const _RowPlayMark();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 30,
      height: 30,
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        shape: BoxShape.circle,
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.55)),
      ),
      child: const Icon(Icons.play_arrow_rounded, size: 20, color: SafiColors.gold),
    );
  }
}

class _ResultRow extends StatelessWidget {
  const _ResultRow({
    required this.result,
    required this.busy,
    required this.onTap,
    required this.onDownload,
    this.onLongPress,
    this.selecting = false,
    this.selected = false,
  });

  final SearchResult result;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onDownload;
  final VoidCallback? onLongPress;
  final bool selecting;
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final duration = result.durationSeconds;
    final views = formatViews(result.viewCount);
    final channel = result.uploader;
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 0),
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: const Color(0xF017181A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SafiColors.line),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // وضع الاختيار: مربع اختيار واضح في أول الصف.
              if (selecting) ...[
                Icon(
                  selected
                      ? Icons.check_circle_rounded
                      : Icons.radio_button_unchecked_rounded,
                  size: 22,
                  color: selected ? SafiColors.gold : SafiColors.muted,
                ),
                const SizedBox(width: 8),
              ],
              // الصورة على حرف اليمين، وعليها شارة المدة.
              ClipRRect(
                borderRadius: BorderRadius.circular(9),
                child: SizedBox(
                  width: 112,
                  height: 64,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.network(
                        result.thumbnailUrl,
                        fit: BoxFit.cover,
                        // الصورة بتتعرض في ١١٢×٦٤: فكّها بحجم أكبر منها
                        // بكتير كان بياكل ذاكرة ويكلّف وقت في السكرول.
                        cacheWidth: 336,
                        cacheHeight: 192,
                        filterQuality: FilterQuality.low,
                        gaplessPlayback: true,
                        errorBuilder: (context, error, stack) => const _ThumbPlaceholder(),
                        loadingBuilder: (context, child, progress) =>
                            progress == null ? child : const _ThumbPlaceholder(),
                      ),
                      // علامة تشغيل على الصورة: الصف كله بيشغّل لما تدوس عليه،
                      // فلازم يبان من الشكل إن ده فيديو بيتشغّل.
                      const Align(
                        alignment: Alignment.center,
                        child: _RowPlayMark(),
                      ),
                      if (duration != null && duration > 0)
                        Positioned(
                          left: 4,
                          bottom: 4,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                            decoration: BoxDecoration(
                              color: Colors.black.withValues(alpha: 0.78),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              formatDuration(duration),
                              style: const TextStyle(
                                fontSize: 10.5,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      displayTitle(result.title),
                      textDirection: directionForTitle(displayTitle(result.title)),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13, height: 1.45, fontWeight: FontWeight.w700),
                    ),
                    if (channel.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 3),
                        child: Text(
                          channel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SafiText.meta.copyWith(fontSize: 11),
                        ),
                      ),
                    if (views != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          views,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: SafiText.meta.copyWith(fontSize: 10.5),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              // زرار التنزيل على حرف الشمال.
              SizedBox(
                width: 40,
                height: 40,
                child: busy
                    ? const Padding(
                        padding: EdgeInsets.all(11),
                        child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
                      )
                    : IconButton(
                        onPressed: onDownload,
                        tooltip: 'نزّل',
                        icon: const Icon(Icons.download_rounded, size: 22, color: SafiColors.gold),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// عدد المشاهدات بالشكل العربي المختصر: 481 ألف، 1.2 مليون.
String? formatViews(int? count) {
  if (count == null || count <= 0) return null;
  if (count >= 1000000) {
    return '${_short(count / 1000000)} مليون مشاهدة';
  }
  if (count >= 1000) {
    return '${_short(count / 1000)} ألف مشاهدة';
  }
  return '${arabicDigits('$count')} مشاهدة';
}

/// فاصلة عربية: النقطة اللاتينية جوه نص عربي بتقلب ترتيب الرقم.
String _short(double value) {
  if (value >= 100) return arabicDigits(value.round().toString());
  final text = value.toStringAsFixed(1);
  final trimmed =
      text.endsWith('.0') ? text.substring(0, text.length - 2) : text;
  return arabicDigits(trimmed).replaceAll('.', '\u066B');
}

/// مكان الصورة وهي بتتحمّل أو لو مفتحتش: لون هادي وأيقونة، مش مربع مكسور.
class _ThumbPlaceholder extends StatelessWidget {
  const _ThumbPlaceholder();

  @override
  Widget build(BuildContext context) {
    return Container(
      color: const Color(0xFF1B1F27),
      child: const Center(
        child: Icon(Icons.movie_outlined, size: 18, color: Colors.white24),
      ),
    );
  }
}

/// آخر القايمة: بيطلب الصفحة اللي بعدها أول ما يبان، وبيقول بصراحة لو خلصت.
class _LoadMoreFooter extends StatefulWidget {
  const _LoadMoreFooter({this.onLoadMore, this.loading = false, this.done = false});

  final VoidCallback? onLoadMore;
  final bool loading;
  final bool done;

  @override
  State<_LoadMoreFooter> createState() => _LoadMoreFooterState();
}

class _LoadMoreFooterState extends State<_LoadMoreFooter> {
  @override
  void initState() {
    super.initState();
    _maybeLoad();
  }

  @override
  void didUpdateWidget(covariant _LoadMoreFooter oldWidget) {
    super.didUpdateWidget(oldWidget);
    _maybeLoad();
  }

  void _maybeLoad() {
    if (widget.done || widget.loading) return;
    final load = widget.onLoadMore;
    if (load == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) load();
    });
  }

  @override
  Widget build(BuildContext context) {
    if (widget.done) {
      return const Padding(
        padding: EdgeInsets.fromLTRB(18, 16, 18, 24),
        child: Center(
          child: Text('مفيش نتايج أكتر', style: TextStyle(fontSize: 11, color: SafiColors.muted)),
        ),
      );
    }
    if (!widget.loading) return const SizedBox(height: 12);
    return const Padding(
      padding: EdgeInsets.fromLTRB(18, 16, 18, 24),
      child: Center(
        child: SizedBox(
          width: 16,
          height: 16,
          child: CircularProgressIndicator(strokeWidth: 2, color: SafiColors.gold),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../format_utils.dart';
import '../models/models.dart';
import '../services/bulk_download.dart';
import '../services/subtitles.dart';
import '../theme/app_theme.dart';
import '../widgets/subtitle_controls.dart';

/// اللي المستخدم اختاره في صفحة التنزيل الجماعي: جودة واحدة، وترجمة واحدة
/// (أو مفيش)، والعناصر اللي فضلت بعد الحذف.
class BulkStart {
  const BulkStart({
    required this.quality,
    required this.subtitle,
    required this.items,
    this.burn = true,
    this.transcript = true,
  });

  final BulkQuality quality;
  final SubtitleTrack? subtitle;
  final List<PlaylistItem> items;

  /// الترجمة تبان في الفيديو اللي في المعرض.
  final bool burn;

  /// ملف النص والترجمة (.txt) في Documents/Safi/الترجمات.
  final bool transcript;
}

/// صفحة التنزيل الجماعي: بتفتح على طول بعد الدوس، من غير أي فحص ولا انتظار
/// صامت. جودة واحدة للكل، وكل فيديو ليه سطره وزر الحذف بتاعه.
class BulkDownloadScreen extends StatefulWidget {
  const BulkDownloadScreen({super.key, required this.items, this.onPlay});

  final List<PlaylistItem> items;

  /// دوسة على صف: المشغّل بيفتح على طول (ملف محلي لو نزل، وإلا بث من نفس
  /// الرابط) — من غير ما التنزيل يتلمس ولا يتوقف.
  /// بيدوس على صف: بيروح للمشغّل مع الدفعة كلها عشان التالي/السابق يشتغلوا.
  final void Function(PlaylistItem item, List<PlaylistItem> batch)? onPlay;

  @override
  State<BulkDownloadScreen> createState() => _BulkDownloadScreenState();
}

class _BulkDownloadScreenState extends State<BulkDownloadScreen> {
  late final List<PlaylistItem> _items = List<PlaylistItem>.of(widget.items);
  BulkQuality _quality = bulkQualities.first;
  bool _withSubtitle = false;
  bool _burn = true;
  bool _transcript = true;
  // اللغة المختارة للدفعة كلها، والتفاصيل مقفولة لحد ما المستخدم يفتحها.
  SubtitleTrack _language = bulkArabicSubtitle;
  bool _subtitleExpanded = false;

  bool get _longWarning =>
      _withSubtitle && _burn && bulkHasLongItem(_items);

  void _remove(PlaylistItem item) {
    setState(() => _items.removeWhere((other) => other.url == item.url));
  }

  void _start() {
    if (_items.isEmpty) return;
    Navigator.of(context).pop(
      BulkStart(
        quality: _quality,
        subtitle: _withSubtitle ? _language : null,
        items: List<PlaylistItem>.unmodifiable(_items),
        burn: _burn,
        transcript: _transcript,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      body: SafiBackground(
        child: SafeArea(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _header(context),
              const SizedBox(height: 6),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(18, 8, 18, 12),
                  children: [
                    const Text('الجودة للكل', style: SafiText.label),
                    const SizedBox(height: 8),
                    _qualityChips(),
                    const SizedBox(height: 16),
                    // نفس كنترول الشيت الواحد بالحرف: سطر مقفول، ولما
                    // يتفتح بيبان اختيار اللغة ومفتاحين كل واحد لخط إنتاجه.
                    SubtitleControls(
                      enabled: _withSubtitle,
                      language: _language,
                      languages: bulkSubtitleLanguages,
                      expanded: _subtitleExpanded,
                      burn: _burn,
                      transcript: _transcript,
                      enabledKey: const ValueKey<String>('bulk-subtitle'),
                      headerKey: const ValueKey<String>('bulk-subtitle-header'),
                      burnKey: const ValueKey<String>('bulk-burn-block'),
                      transcriptKey:
                          const ValueKey<String>('bulk-transcript-block'),
                      onEnabled: (value) => setState(() {
                        _withSubtitle = value;
                        if (value) _subtitleExpanded = true;
                      }),
                      onLanguage: (track) => setState(() => _language = track),
                      onExpanded: (value) =>
                          setState(() => _subtitleExpanded = value),
                      onBurn: (value) => setState(() => _burn = value),
                      onTranscript: (value) =>
                          setState(() => _transcript = value),
                    ),
                    // فيديو ٤٥ دقيقة أو أكتر بيتعمل من أول وجديد، فالوقت
                    // أطول — بنقولها قبل ما يبدأ مش بعد ما يستنى.
                    if (_withSubtitle && _burn && _longWarning)
                      Padding(
                        padding: const EdgeInsets.only(top: 6),
                        child: Text(
                          'فيه فيديو ٤٥ دقيقة أو أكتر: الفيديو هيتعمل من أول وجديد، فالوقت أطول.',
                          style: SafiText.meta.copyWith(color: SafiColors.gold),
                        ),
                      ),
                    const SizedBox(height: 18),
                    Text('المختار (${_items.length})', style: SafiText.label),
                    const SizedBox(height: 8),
                    if (_items.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 18),
                        child: Text(
                          'مفيش حاجة مختارة. ارجع واختار فيديو واحد على الأقل.',
                          style: SafiText.meta,
                        ),
                      )
                    else
                      for (final item in _items) _row(item),
                  ],
                ),
              ),
              _bottomBar(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _header(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 6, 18, 0),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back_rounded, color: SafiColors.text),
            tooltip: 'رجوع',
          ),
          const SizedBox(width: 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('تنزيل ${widget.items.length} فيديو', style: SafiText.section),
                const SizedBox(height: 3),
                const Text('جودة واحدة للكل، وتقدر تشيل أي واحد قبل البدء.', style: SafiText.meta),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _qualityChips() {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final quality in bulkQualities)
          _chip(
            key: ValueKey<String>('bulk-quality-${quality.id}'),
            label: quality.label,
            selected: _quality.id == quality.id,
            onTap: () => setState(() => _quality = quality),
          ),
      ],
    );
  }

  Widget _chip({
    required Key key,
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? SafiColors.goldDim : Colors.white.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? SafiColors.gold : SafiColors.line,
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w800,
            color: selected ? SafiColors.gold : SafiColors.text,
          ),
        ),
      ),
    );
  }

  Widget _row(PlaylistItem item) {
    final seconds = item.durationSeconds;
    final duration = seconds == null ? '' : formatDuration(seconds);
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: SafiColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SafiColors.line),
      ),
      child: GestureDetector(
        key: ValueKey<String>('bulk-play-${item.id}'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onPlay == null
            ? null
            : () => widget.onPlay!(item, _items),
        child: Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 68,
              height: 42,
              child: item.thumbnailUrl.isEmpty
                  ? const ColoredBox(color: SafiColors.surfaceAlt)
                  : Image.network(
                      item.thumbnailUrl,
                      fit: BoxFit.cover,
                      cacheWidth: 204,
                      cacheHeight: 126,
                      filterQuality: FilterQuality.low,
                      errorBuilder: (context, error, stack) =>
                          const ColoredBox(color: SafiColors.surfaceAlt),
                      loadingBuilder: (context, child, progress) =>
                          progress == null
                          ? child
                          : const ColoredBox(color: SafiColors.surfaceAlt),
                    ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: SafiText.cardTitle,
                ),
                if (duration.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(duration, style: SafiText.meta),
                ],
              ],
            ),
          ),
          IconButton(
            key: ValueKey<String>('bulk-remove-${item.id}'),
            onPressed: () => _remove(item),
            icon: const Icon(Icons.close_rounded, size: 18, color: SafiColors.muted),
            tooltip: 'شيل من القايمة',
          ),
        ],
        ),
      ),
    );
  }

  Widget _bottomBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 6, 18, 14),
      child: SizedBox(
        height: 48,
        child: FilledButton(
          key: const ValueKey<String>('bulk-start'),
          onPressed: _items.isEmpty ? null : _start,
          style: FilledButton.styleFrom(
            backgroundColor: SafiColors.gold,
            foregroundColor: const Color(0xFF1A1206),
            disabledBackgroundColor: SafiColors.surfaceAlt,
            disabledForegroundColor: SafiColors.muted,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
            textStyle: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w800,
              fontFamily: 'Noto Sans Arabic',
              fontFamilyFallback: kFontFallback,
            ),
          ),
          child: Text('ابدأ تنزيل الكل (${_items.length})'),
        ),
      ),
    );
  }
}

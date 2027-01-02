import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../services/transcript.dart';
import '../theme/app_theme.dart';

/// قراءة النص والترجمة: تابين لما الاتنين موجودين، وقسم واحد لما فيه واحد.
///
/// السطور بتتحدد وتتنسخ واحدة واحدة، وفيه زرار نسخ للتاب الحالي ونسخ
/// الاتنين، ومشاركة النص، وفتح ملف `.txt` اللي اتحفظ في Documents/Safi.
class TranscriptScreen extends StatefulWidget {
  const TranscriptScreen({
    super.key,
    required this.transcript,
    required this.onShare,
    this.onOpenFile,
    this.onOpenTranscriptsFolder,
  });

  final Transcript transcript;
  final ValueChanged<String> onShare;
  final VoidCallback? onOpenFile;

  /// فتح مجلد الترجمات (Documents/Safi/الترجمات) من جوّه القارئ.
  final VoidCallback? onOpenTranscriptsFolder;

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  int _tab = 0;

  /// تكبير الخط: القارئ بيتقري على الشاشة، والنص العربي محتاج سطر أوسع.
  double _scale = 1.0;

  static const double _minScale = 0.85;
  static const double _maxScale = 1.6;

  String get _bothText {
    final parts = <String>[];
    if (widget.transcript.hasArabic) {
      parts.add('الترجمة العربية\n${widget.transcript.arabicText}');
    }
    if (widget.transcript.hasOriginal) {
      final label = widget.transcript.originalLabel.isEmpty
          ? 'النص الأصلي'
          : 'النص الأصلي (${widget.transcript.originalLabel})';
      parts.add('$label\n${widget.transcript.originalText}');
    }
    return parts.join('\n\n');
  }

  Future<void> _copy(String text, String what) async {
    if (text.trim().isEmpty) return;
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('اتنسخ $what'), duration: const Duration(seconds: 2)),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.transcript;
    final both = t.hasArabic && t.hasOriginal;
    final tabs = <String>[
      if (t.hasArabic) 'الترجمة العربية',
      if (t.hasOriginal) 'النص الأصلي',
    ];
    final activeIndex = _tab.clamp(0, tabs.isEmpty ? 0 : tabs.length - 1);
    final body = activeIndex == 0 && t.hasArabic
        ? t.arabicText
        : (t.hasOriginal ? t.originalText : t.arabicText);
    final rtl = activeIndex == 0 && t.hasArabic;

    return Scaffold(
      backgroundColor: SafiColors.background,
      appBar: AppBar(
        backgroundColor: SafiColors.background,
        elevation: 0,
        automaticallyImplyLeading: false,
        // زرار إغلاق واحد واضح: القارئ مسار كامل، ومفيش سحب-للأسفل
        // بيتنافس مع تحديد النص والتمرير.
        leading: IconButton(
          key: const ValueKey<String>('transcript-close'),
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.close_rounded, size: 20),
          color: SafiColors.text,
          tooltip: 'إغلاق',
        ),
        title: const Text('النص والترجمة', style: SafiText.section),
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (tabs.length > 1)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 6, 16, 0),
                child: Row(
                  children: [
                    for (var i = 0; i < tabs.length; i++)
                      Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: ChoiceChip(
                          label: Text(tabs[i]),
                          selected: activeIndex == i,
                          onSelected: (_) => setState(() => _tab = i),
                          labelStyle: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: activeIndex == i
                                ? SafiColors.background
                                : SafiColors.muted,
                          ),
                          selectedColor: SafiColors.gold,
                          backgroundColor: SafiColors.surface,
                        ),
                      ),
                  ],
                ),
              ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 12, 18, 12),
                child: Directionality(
                  textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _header(t),
                      const SizedBox(height: 10),
                      // فقرات، مش كتلة نص واحدة: كل فقرة بطاقة بتتقري لوحدها
                      // وبتتنسخ لوحدها.
                      for (final paragraph in body
                          .split(RegExp(r'\n\s*\n'))
                          .map((p) => p.trim())
                          .where((p) => p.isNotEmpty))
                        _paragraph(paragraph, rtl: rtl),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 12, 10),
              child: Row(
                children: [
                  Expanded(
                    child: _Action(
                      icon: Icons.copy_rounded,
                      label: 'نسخ',
                      onTap: () => _copy(body, 'النص'),
                    ),
                  ),
                  if (both)
                    Expanded(
                      child: _Action(
                        icon: Icons.copy_all_rounded,
                        label: 'نسخ الاتنين',
                        onTap: () => _copy(_bothText, 'النصين'),
                      ),
                    ),
                  Expanded(
                    child: _Action(
                      icon: Icons.share_outlined,
                      label: 'مشاركة',
                      onTap: () {
                        final text = _bothText.trim().isEmpty ? body : _bothText;
                        if (text.trim().isNotEmpty) widget.onShare(text);
                      },
                    ),
                  ),
                  if (widget.onOpenFile != null)
                    Expanded(
                      child: _Action(
                        icon: Icons.description_outlined,
                        label: 'فتح الملف',
                        onTap: widget.onOpenFile!,
                      ),
                    ),
                  if (widget.onOpenTranscriptsFolder != null)
                    Expanded(
                      child: _Action(
                        icon: Icons.folder_special_rounded,
                        label: 'مجلد الترجمات',
                        onTap: widget.onOpenTranscriptsFolder!,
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

  /// ترويسة القارئ: العنوان، والمنصة والمدة واللغة، وتاريخ الحفظ.
  Widget _header(Transcript t) {
    final meta = <String>[
      if (t.platform.isNotEmpty) t.platform,
      if (t.durationSeconds > 0)
        '${t.durationSeconds ~/ 60}:${(t.durationSeconds % 60).toString().padLeft(2, '0')}',
      if (t.languagePair.isNotEmpty) t.languagePair,
    ];
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 11),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SafiColors.line),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            t.title.isEmpty ? 'نص الفيديو' : t.title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: SafiText.section,
          ),
          if (meta.isNotEmpty) ...[
            const SizedBox(height: 6),
            Row(
              children: [
                // شيب اللغة: النص ده إيه بالظبط، من غير ما المستخدم يخمّن.
                Container(
                  key: const ValueKey<String>('transcript-lang-chip'),
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                  decoration: BoxDecoration(
                    color: SafiColors.gold.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(SafiRadius.chip),
                  ),
                  child: Text(
                    t.languagePair.isEmpty ? 'نص' : t.languagePair,
                    style: const TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w700,
                      color: SafiColors.gold,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    meta.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: SafiText.meta,
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: 6),
          Row(
            children: [
              const Text('حجم الخط', style: SafiText.label),
              const SizedBox(width: 8),
              _ZoomButton(
                icon: Icons.remove_rounded,
                onTap: _scale <= _minScale
                    ? null
                    : () => setState(() => _scale = (_scale - 0.15).clamp(_minScale, _maxScale)),
              ),
              const SizedBox(width: 6),
              _ZoomButton(
                icon: Icons.add_rounded,
                onTap: _scale >= _maxScale
                    ? null
                    : () => setState(() => _scale = (_scale + 0.15).clamp(_minScale, _maxScale)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _paragraph(String text, {required bool rtl}) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      decoration: BoxDecoration(
        color: SafiColors.surface,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: SafiColors.line),
      ),
      child: SelectableText(
        text,
        textAlign: rtl ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          fontSize: 15 * _scale,
          height: 1.8,
          color: SafiColors.text,
        ),
      ),
    );
  }

}

/// زرار تكبير/تصغير صغير في ترويسة القارئ.
class _ZoomButton extends StatelessWidget {
  const _ZoomButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        width: 28,
        height: 26,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: onTap == null ? 0.02 : 0.06),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: SafiColors.line),
        ),
        child: Icon(
          icon,
          size: 16,
          color: onTap == null ? SafiColors.muted.withValues(alpha: 0.4) : SafiColors.gold,
        ),
      ),
    );
  }
}

class _Action extends StatelessWidget {
  const _Action({required this.icon, required this.label, required this.onTap});

  final IconData icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 18, color: SafiColors.gold),
            const SizedBox(height: 3),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 10.5,
                fontWeight: FontWeight.w700,
                color: SafiColors.muted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

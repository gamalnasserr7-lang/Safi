import 'package:flutter/material.dart';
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
  });

  final Transcript transcript;
  final ValueChanged<String> onShare;
  final VoidCallback? onOpenFile;

  @override
  State<TranscriptScreen> createState() => _TranscriptScreenState();
}

class _TranscriptScreenState extends State<TranscriptScreen> {
  int _tab = 0;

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
                  child: SelectableText(
                    body,
                    textAlign: rtl ? TextAlign.right : TextAlign.left,
                    style: const TextStyle(
                      fontSize: 15,
                      height: 1.9,
                      color: SafiColors.text,
                    ),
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
                ],
              ),
            ),
          ],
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

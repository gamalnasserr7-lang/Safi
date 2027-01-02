/// كنترول الترجمة المشترك بين شيت الجودة الواحد وصفحة التنزيل الجماعي.
///
/// الشكل المطلوب واحد في الاتنين: سطر مقفول بيقول الترجمة مطلوبة ولا لأ
/// وبأي لغة، ولما يتفتح بيبان اختيار اللغة (عربي/English) وتحته مفتاحين،
/// كل واحد بيمشي خط إنتاجه لوحده: الفيديو نفسه (إظهار) وملف النص في
/// Documents/Safi/الترجمات.
library;

import 'package:material_ui/material_ui.dart';

import '../services/subtitles.dart';
import '../theme/app_theme.dart';

class SubtitleControls extends StatelessWidget {
  const SubtitleControls({
    super.key,
    required this.enabled,
    required this.language,
    required this.languages,
    required this.expanded,
    required this.burn,
    required this.transcript,
    required this.onEnabled,
    required this.onLanguage,
    required this.onExpanded,
    required this.onBurn,
    required this.onTranscript,
    this.enabledKey = const ValueKey<String>('subtitle-enabled'),
    this.headerKey = const ValueKey<String>('subtitle-header'),
    this.burnKey = const ValueKey<String>('subtitle-burn'),
    this.transcriptKey = const ValueKey<String>('subtitle-transcript'),
  });

  /// الترجمة مطلوبة أصلًا؟
  final bool enabled;

  /// اللغة المختارة دلوقتي.
  final SubtitleTrack language;

  /// اللغات المتاحة (عربي/English في الجماعي، واللي الفيديو عنده في الواحد).
  final List<SubtitleTrack> languages;

  /// السطر مفتوح (بيبان فيه الاختيار والمفاتيح) ولا مقفول؟
  final bool expanded;

  final bool burn;
  final bool transcript;

  final ValueChanged<bool> onEnabled;
  final ValueChanged<SubtitleTrack> onLanguage;
  final ValueChanged<bool> onExpanded;
  final ValueChanged<bool> onBurn;
  final ValueChanged<bool> onTranscript;

  final Key enabledKey;
  final Key headerKey;
  final Key burnKey;
  final Key transcriptKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: enabled ? 0.05 : 0.03),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: enabled
              ? SafiColors.gold.withValues(alpha: 0.35)
              : SafiColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // السطر المقفول: مفتاح الترجمة + ملخص (اللغة والحالة) + سهم الفتح.
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'ترجمة مع الفيديو',
                      style: TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: SafiColors.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      enabled
                          ? '${language.name} · ${burn ? 'جزء من الفيديو' : 'ملف جنب الفيديو'}'
                          : 'مفيش ترجمة - الفيديو ينزل زي ما هو',
                      style: SafiText.meta,
                    ),
                  ],
                ),
              ),
              Switch(
                key: enabledKey,
                value: enabled,
                activeThumbColor: SafiColors.gold,
                onChanged: onEnabled,
              ),
              // السهم بيفتح ويقفل التفاصيل. مقفول افتراضيًا عشان الشاشة
              // تفضل قصيرة على الموبايل.
              IconButton(
                key: headerKey,
                tooltip: expanded ? 'اقفل تفاصيل الترجمة' : 'افتح تفاصيل الترجمة',
                onPressed: () => onExpanded(!expanded),
                icon: Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: enabled ? SafiColors.gold : SafiColors.muted,
                ),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 6),
            if (languages.length > 1) ...[
              const Text('اللغة', style: SafiText.label),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                children: [
                  for (final track in languages)
                    ChoiceChip(
                      key: ValueKey<String>('subtitle-lang-${track.code}'),
                      label: Text(track.name),
                      selected: track.code == language.code,
                      onSelected: (_) => onLanguage(track),
                      selectedColor: SafiColors.gold.withValues(alpha: 0.18),
                      labelStyle: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: track.code == language.code
                            ? SafiColors.gold
                            : SafiColors.muted,
                      ),
                      backgroundColor: Colors.white.withValues(alpha: 0.04),
                      side: BorderSide(
                        color: track.code == language.code
                            ? SafiColors.gold.withValues(alpha: 0.5)
                            : SafiColors.edge,
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 10),
            ],
            _row(
              rowKey: burnKey,
              title: 'إظهار الترجمة في الفيديو',
              caption: burn
                  ? 'الترجمة تبقى جزء من الصورة، وبتاخد وقت أطول شوية.'
                  : 'الفيديو ينزل زي ما هو، والترجمة ملف جنبه.',
              value: burn,
              onChanged: onBurn,
              enabled: enabled,
            ),
            const SizedBox(height: 8),
            _row(
              rowKey: transcriptKey,
              title: 'ملف النص والترجمة',
              caption: transcript
                  ? 'ملف .txt فيه النص في Documents/Safi/الترجمات.'
                  : 'مفيش ملف نص، والترجمة ملف .srt جنب الفيديو بس.',
              value: transcript,
              onChanged: onTranscript,
              enabled: enabled,
            ),
          ],
        ],
      ),
    );
  }

  Widget _row({
    required Key rowKey,
    required String title,
    required String caption,
    required bool value,
    required ValueChanged<bool> onChanged,
    required bool enabled,
  }) {
    // الصف كله بيدوس، مش المفتاح لوحده: مساحة الدوس على الموبايل صغيرة،
    // والناس بتدوس على الكلام.
    return GestureDetector(
      key: rowKey,
      behavior: HitTestBehavior.opaque,
      onTap: enabled ? () => onChanged(!value) : null,
      child: Container(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 9),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: value && enabled ? 0.05 : 0.02),
        borderRadius: BorderRadius.circular(10),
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
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: SafiColors.text,
                  ),
                ),
                const SizedBox(height: 3),
                Text(caption, style: SafiText.meta),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // المفتاح بيتقفل لو الترجمة نفسها مقفولة: مفيش خط إنتاج شغّال
          // من غير ترجمة، والمستخدم مايتلخبطش في خيارات مالهاش أثر.
          Switch(
            value: value && enabled,
            activeThumbColor: SafiColors.gold,
            onChanged: enabled ? onChanged : null,
          ),
        ],
      ),
      ),
    );
  }
}

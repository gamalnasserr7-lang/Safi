/// لوحة تاب «نص فقط» في شيت التنزيل.
///
/// كل حاجة هنا بتغيّر نفس القيمة اللي التنفيذ بيقراها: الوجهة، التوقيت،
/// واللغات. مفيش خيار بيتعرض ومش بيتنفّذ.
library;

import 'package:flutter/material.dart';

import '../services/subtitles.dart';
import '../services/transcript.dart';
import '../services/text_only.dart';
import '../theme/app_theme.dart';

class TextOnlyPanel extends StatelessWidget {
  const TextOnlyPanel({
    super.key,
    required this.settings,
    required this.tracks,
    required this.onChanged,
    required this.onPickFolder,
    required this.onResetFolder,
    this.originalCode = '',
    this.onOriginalCode,
    this.busy = false,
  });

  final TextOnlySettings settings;

  /// الترجمات المتاحة للفيديو (من المحرك). فاضية = مفيش نص.
  final List<SubtitleTrack> tracks;

  final ValueChanged<TextOnlySettings> onChanged;

  /// «تغيير المجلد» بـSAF، و«الافتراضي» بيرجّع Documents/Safi/الترجمات.
  final Future<void> Function() onPickFolder;
  final Future<void> Function() onResetFolder;

  /// لغة النص الأصلي المختارة (كود الترجمة)، والاختيار بتاعها.
  final String originalCode;
  final ValueChanged<String>? onOriginalCode;

  final bool busy;

  @override
  Widget build(BuildContext context) {
    final usable = tracks.where((track) => track.translateTo == null).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (usable.isEmpty)
          Container(
            key: const ValueKey<String>('text-only-empty'),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.03),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: SafiColors.line),
            ),
            child: Text(
              noCaptionsMessage,
              style: SafiText.meta.copyWith(height: 1.7),
            ),
          ),
        for (final output in TextOutput.values)
          _Choice(
            key: ValueKey<String>('text-output-${output.name}'),
            label: output.label,
            selected: settings.output == output,
            onTap: () => onChanged(settings.copyWith(output: output)),
          ),
        if (usable.length > 1 && onOriginalCode != null) ...[
          const SizedBox(height: 6),
          _Choice(
            key: const ValueKey<String>('text-other-langs'),
            label: 'إظهار باقي الترجمات',
            selected: false,
            trailing: const Icon(
              Icons.expand_more_rounded,
              size: 18,
              color: SafiColors.muted,
            ),
            onTap: () => _showLanguages(context, usable),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 2, 4, 8),
            child: Text(
              'الأصلي: ${languageLabelFor(originalCode)}',
              style: SafiText.meta,
            ),
          ),
        ],
        Container(
          margin: const EdgeInsets.only(top: 6),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SafiColors.line),
          ),
          // Material شفاف: SwitchListTile بيرسم الحبر على أقرب Material،
          // وContainer الملون بيخفيه (نفس اللي حصل في قسم الدرع).
          child: Material(
            type: MaterialType.transparency,
            child: SwitchListTile(
            key: const ValueKey<String>('text-timestamps'),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            dense: true,
            value: settings.includeTimestamps,
            activeThumbColor: SafiColors.gold,
            onChanged: busy
                ? null
                : (value) =>
                    onChanged(settings.copyWith(includeTimestamps: value)),
            title: const Text(
              'إظهار التوقيت',
              style: TextStyle(fontSize: 12.5, color: SafiColors.text),
            ),
            subtitle: Text(
              settings.includeTimestamps
                  ? 'كل سطر بيبدأ بتوقيته.'
                  : 'نص متصل من غير أرقام وقت.',
              style: SafiText.meta,
            ),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Container(
          key: const ValueKey<String>('text-folder-row'),
          padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: SafiColors.line),
          ),
          child: Row(
            children: [
              const Icon(
                Icons.folder_outlined,
                size: 16,
                color: SafiColors.muted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'وجهة الحفظ',
                      style: TextStyle(fontSize: 12, color: SafiColors.text),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      settings.folder,
                      key: const ValueKey<String>('text-folder-label'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: SafiText.meta,
                    ),
                  ],
                ),
              ),
              TextButton(
                key: const ValueKey<String>('text-folder-pick'),
                onPressed: busy ? null : () => onPickFolder(),
                child: const Text(
                  'تغيير المجلد',
                  style: TextStyle(fontSize: 11.5, color: SafiColors.gold),
                ),
              ),
              if (!settings.isDefaultFolder)
                TextButton(
                  key: const ValueKey<String>('text-folder-reset'),
                  onPressed: busy ? null : () => onResetFolder(),
                  child: const Text(
                    'الافتراضي',
                    style: TextStyle(fontSize: 11.5, color: SafiColors.muted),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Future<void> _showLanguages(
    BuildContext context,
    List<SubtitleTrack> usable,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: SafiColors.surface,
      builder: (sheetContext) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            for (final track in usable)
              ListTile(
                key: ValueKey<String>('text-lang-${track.code}'),
                title: Text(
                  languageLabelFor(track.code),
                  style: const TextStyle(fontSize: 13, color: SafiColors.text),
                ),
                trailing: track.code == originalCode
                    ? const Icon(
                        Icons.check_rounded,
                        size: 18,
                        color: SafiColors.gold,
                      )
                    : null,
                onTap: () => Navigator.of(sheetContext).pop(track.code),
              ),
          ],
        ),
      ),
    );
    if (picked != null) onOriginalCode?.call(picked);
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
    this.trailing,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          decoration: BoxDecoration(
            color: selected
                ? SafiColors.gold.withValues(alpha: 0.12)
                : Colors.white.withValues(alpha: 0.03),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? SafiColors.gold : SafiColors.line,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected
                    ? Icons.radio_button_checked_rounded
                    : Icons.radio_button_unchecked_rounded,
                size: 16,
                color: selected ? SafiColors.gold : SafiColors.muted,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                    color: SafiColors.text,
                  ),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

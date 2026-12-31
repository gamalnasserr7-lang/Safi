/// اختيار الوضع في شيت التنزيل: تلات كروت متراكبة بدل صف تابات.
///
/// كل كارت بيقول بيعمل إيه في سطر، والدوسة بتفتح خيارات الوضع ده. الفيديو
/// والصوت والنص فقط — نفس الأوضاع اللي كانت في التابات، بمدخل أوضح.
library;

import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// الأوضاع التلاتة.
enum DownloadMode { video, audio, text }

extension DownloadModeLabel on DownloadMode {
  String get title => switch (this) {
        DownloadMode.video => 'فيديو',
        DownloadMode.audio => 'صوت',
        DownloadMode.text => 'نص فقط',
      };

  /// سطر واحد بيقول بيدّي إيه فعلًا.
  String get blurb => switch (this) {
        DownloadMode.video =>
          'أعلى جودة للصورة، ولو حبيت تقص مقطع أو تظهر الترجمة في الفيديو.',
        DownloadMode.audio =>
          'ملف صوت بس، أخف بكتير، ومعاه ملف الترجمة والنص لو موجودين.',
        DownloadMode.text =>
          'النص أو الترجمة كملف، بلا أي فيديو أو صوت على الجهاز.',
      };

  IconData get icon => switch (this) {
        DownloadMode.video => Icons.movie_outlined,
        DownloadMode.audio => Icons.music_note_rounded,
        DownloadMode.text => Icons.article_outlined,
      };
}

/// الكروت التلاتة، واحد تحت التاني.
class ModeCards extends StatelessWidget {
  const ModeCards({super.key, required this.onPick, this.busy = false});

  final ValueChanged<DownloadMode> onPick;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final mode in DownloadMode.values) ...[
          _ModeCard(
            mode: mode,
            busy: busy,
            onTap: () => onPick(mode),
          ),
          if (mode != DownloadMode.values.last) const SizedBox(height: 10),
        ],
      ],
    );
  }
}

class _ModeCard extends StatelessWidget {
  const _ModeCard({
    required this.mode,
    required this.onTap,
    required this.busy,
  });

  final DownloadMode mode;
  final VoidCallback onTap;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final accent = mode == DownloadMode.text ? SafiColors.green : SafiColors.gold;
    return Opacity(
      opacity: busy ? 0.5 : 1,
      child: InkWell(
        key: ValueKey<String>('mode-card-${mode.name}'),
        onTap: busy ? null : onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.fromLTRB(14, 14, 12, 14),
          decoration: BoxDecoration(
            gradient: LinearGradient(
              colors: <Color>[
                accent.withValues(alpha: 0.10),
                Colors.white.withValues(alpha: 0.02),
              ],
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
            ),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accent.withValues(alpha: 0.28)),
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(mode.icon, size: 25, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      mode.title,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w900,
                        color: SafiColors.text,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      mode.blurb,
                      style: const TextStyle(
                        fontSize: 12.5,
                        height: 1.6,
                        fontWeight: FontWeight.w500,
                        color: SafiColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Icon(
                Icons.chevron_left_rounded,
                size: 24,
                color: accent.withValues(alpha: 0.8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// شيت الدرع: تلات أوضاع لو المساعد متسطب، ومعلومات هادية لو مش متسطب.
///
/// مفيش شيل موسيقى ولا تمويه جوه صافي: الشيت ده بيسلّم الملف للمساعد بس.
library;

import 'package:flutter/material.dart';

import '../services/shield_bridge.dart';
import '../theme/app_theme.dart';

/// بيرجّع الوضع اللي المستخدم اختاره، أو null لو قفل.
Future<ShieldMode?> showShieldModeSheet(
  BuildContext context, {
  required bool installed,
  required bool audioOnly,
}) {
  if (!installed) {
    return showShieldInfoSheet(context);
  }
  return showModalBottomSheet<ShieldMode>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (sheetContext) => _ShieldSheet(
      modes: shieldModesFor(audioOnly: audioOnly),
    ),
  );
}

/// شيت المعلومات: المساعد مش متسطب، والرابط لسه مش موجود.
Future<ShieldMode?> showShieldInfoSheet(BuildContext context) {
  return showModalBottomSheet<ShieldMode>(
    context: context,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => const _ShieldInfoSheet(),
  );
}

class _ShieldSheet extends StatelessWidget {
  const _ShieldSheet({required this.modes});

  final List<ShieldMode> modes;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        key: const ValueKey<String>('shield-sheet'),
        decoration: const BoxDecoration(
          color: SafiColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 10),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.18),
                    borderRadius: BorderRadius.circular(99),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  'الدرع',
                  style: TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w900,
                    color: SafiColors.text,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 18),
                child: Text(
                  'بيبدأ من الموضع اللي واقف عليه.',
                  style: SafiText.meta,
                ),
              ),
              const SizedBox(height: 12),
              // Material هنا: ListTile بيرسم الحبر على أقرب Material،
              // وContainer الملون كان بيخفيه.
              Material(
                color: Colors.transparent,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final mode in modes)
                      ListTile(
                  key: ValueKey<String>('shield-mode-${mode.wire}'),
                  title: Text(
                    mode.label,
                    style: const TextStyle(
                      fontSize: 13,
                      color: SafiColors.text,
                    ),
                  ),
                  trailing: const Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: SafiColors.muted,
                  ),
                        onTap: () => Navigator.of(context).pop(mode),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _ShieldInfoSheet extends StatelessWidget {
  const _ShieldInfoSheet();

  @override
  Widget build(BuildContext context) {
    final hasRelease = shieldReleaseUrlValid(kShieldReleaseUrl);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Container(
        key: const ValueKey<String>('shield-info-sheet'),
        decoration: const BoxDecoration(
          color: SafiColors.surface,
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  shieldNotInstalledTitle,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w900,
                    color: SafiColors.text,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  shieldNotInstalledBody,
                  style: SafiText.meta.copyWith(height: 1.8),
                ),
                const SizedBox(height: 14),
                if (hasRelease)
                  SizedBox(
                    height: 42,
                    child: FilledButton(
                      key: const ValueKey<String>('shield-release-open'),
                      onPressed: () => Navigator.of(context).pop(),
                      style: FilledButton.styleFrom(
                        backgroundColor: SafiColors.gold,
                        foregroundColor: const Color(0xFF1A1206),
                      ),
                      child: const Text(
                        'افتح صفحة المساعد',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  )
                else
                  Container(
                    key: const ValueKey<String>('shield-coming-soon'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.03),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: SafiColors.line),
                    ),
                    child: Text(
                      shieldComingSoonLabel,
                      style: SafiText.meta,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// شريط التحديث الدائم تحت العنوان: بيقعد طول ما فيه نسخة أحدث، ومابيختفيش
/// لوحده. زرار «حدّث» بيفتح التنزيل.
class UpdateBar extends StatelessWidget {
  const UpdateBar({super.key, required this.onUpdate, this.version});

  final VoidCallback onUpdate;

  /// رقم النسخة الجديدة لو معروف.
  final String? version;

  @override
  Widget build(BuildContext context) {
    final label = version == null || version!.isEmpty ? '' : ' · $version';
    return Container(
      margin: const EdgeInsets.fromLTRB(18, 10, 18, 0),
      padding: const EdgeInsets.fromLTRB(12, 9, 8, 9),
      decoration: BoxDecoration(
        color: SafiColors.gold.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.45)),
      ),
      child: Row(
        children: [
          const Icon(Icons.arrow_circle_up_rounded, size: 17, color: SafiColors.gold),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'في تحديث جديد لصافي$label',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 11.5, fontWeight: FontWeight.w700, color: SafiColors.text),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onUpdate,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              decoration: BoxDecoration(
                color: SafiColors.gold,
                borderRadius: BorderRadius.circular(SafiRadius.chip),
              ),
              child: const Text(
                'حدّث',
                style: TextStyle(fontSize: 11, fontWeight: FontWeight.w800, color: Colors.black),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// كارت التحديث اللي بيظهر في نص الشاشة بعد شاشة «صلّي على النبي»: مرة واحدة
/// في كل فتحة، وبس لما فيه نسخة أحدث. علامة X بتقفله للفتحة دي بس.
class UpdatePromptCard extends StatelessWidget {
  const UpdatePromptCard({super.key, required this.onUpdate, required this.onDismiss, this.version});

  final VoidCallback onUpdate;
  final VoidCallback onDismiss;
  final String? version;

  @override
  Widget build(BuildContext context) {
    final label = version == null || version!.isEmpty ? '' : ' · $version';
    return Dialog(
      backgroundColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 22),
      child: Container(
        padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
        decoration: BoxDecoration(
          color: const Color(0xFF14161A),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: SafiColors.gold.withValues(alpha: 0.45)),
          boxShadow: const <BoxShadow>[BoxShadow(color: SafiColors.glow, blurRadius: 26)],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: SafiColors.gold.withValues(alpha: 0.16),
                  ),
                  child: const Icon(Icons.arrow_circle_up_rounded, size: 21, color: SafiColors.gold),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(
                    'في تحديث جديد لصافي$label',
                    style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w800, color: SafiColors.text),
                  ),
                ),
                // الإكس: بيقفل الكارت للفتحة دي بس، وبيرجع تاني المرة الجاية.
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDismiss,
                  child: const Padding(
                    padding: EdgeInsets.all(4),
                    child: Icon(Icons.close_rounded, size: 18, color: SafiColors.muted),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            const Text(
              'نزّل النسخة الجديدة وثبّتها من جوّه التطبيق. كل حاجة بتتحفظ زي ما هي.',
              style: TextStyle(fontSize: 12.5, height: 1.6, color: SafiColors.muted),
            ),
            const SizedBox(height: 18),
            Row(
              children: <Widget>[
                Expanded(
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTap: onUpdate,
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: SafiColors.gold,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Text(
                        'تحديث',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800, color: Colors.black),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: onDismiss,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 13),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: SafiColors.edge),
                    ),
                    child: const Text(
                      'بعدين',
                      style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: SafiColors.muted),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

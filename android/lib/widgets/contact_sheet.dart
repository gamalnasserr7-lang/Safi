import 'package:material_ui/material_ui.dart';

import '../services/contact_links.dart';
import '../theme/app_theme.dart';

/// شيت «كلّم صافي»: طريق واحد للتواصل (واتساب)، ومن غير أي جمع بيانات.
Future<void> showContactSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    backgroundColor: Colors.transparent,
    isScrollControlled: true,
    builder: (_) => const ContactSheet(),
  );
}

class ContactSheet extends StatelessWidget {
  const ContactSheet({super.key});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.all(10),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 18),
      decoration: BoxDecoration(
        color: const Color(0xFF15130E),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: SafiColors.gold.withValues(alpha: 0.28)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: SafiColors.line,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'كلّم صافي',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 14, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            const Text(
              'دوس وهتفتحلك محادثة واتساب على طول.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 10.5, height: 1.6, color: SafiColors.muted),
            ),
            const SizedBox(height: 14),
            _ContactPick(
              icon: Icons.chat_rounded,
              title: 'واتساب',
              subtitle: 'أسرع طريقة، على نفس رقمي',
              target: ContactLinks.whatsappTarget,
            ),
            const SizedBox(height: 12),
            const Text(
              'مفيش حساب ولا جمع بيانات: التطبيق بيفتح المحادثة بس، ومابيبعتش أي حاجة لوحده.',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 9.5, height: 1.6, color: SafiColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactPick extends StatelessWidget {
  const _ContactPick({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.target,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final ContactTarget target;

  Future<void> _open(BuildContext context) async {
    final messenger = ScaffoldMessenger.maybeOf(context);
    Navigator.of(context).pop();
    final opened = await ContactLinks.open(target);
    if (messenger == null) return;
    if (!opened) {
      messenger.showSnackBar(
        const SnackBar(content: Text('مقدرتش أفتح المحادثة. جرّب من متصفح الجهاز.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: () => _open(context),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 12, 11),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: SafiColors.edge),
        ),
        child: Row(
          children: [
            Container(
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                color: SafiColors.goldDim,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 16, color: SafiColors.gold),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title,
                      style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700)),
                  const SizedBox(height: 2),
                  Text(subtitle,
                      style: const TextStyle(fontSize: 9.5, color: SafiColors.muted)),
                ],
              ),
            ),
            const Icon(Icons.chevron_left_rounded, size: 17, color: SafiColors.muted),
          ],
        ),
      ),
    );
  }
}

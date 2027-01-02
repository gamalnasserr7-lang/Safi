import 'package:material_ui/material_ui.dart';

import '../services/vault_lock.dart';
import '../theme/app_theme.dart';

/// «الخزنة محتاجة قفل على الهاتف»: بتظهر بدل ما الخزنة تفتح من غير قفل.
///
/// الطلب: لو الجهاز مالوش رمز قفل شاشة، الخزنة ماتفتحش مفتوحة. الشاشة دي
/// بتقول للمستخدم السبب، وببتدي له شاشة قفل الشاشة في الإعدادات، وفيه
/// رجوع من غير ما يعمل حاجة.
class VaultLockNeededScreen extends StatefulWidget {
  const VaultLockNeededScreen({super.key, required this.lock});

  final VaultLock lock;

  @override
  State<VaultLockNeededScreen> createState() => _VaultLockNeededScreenState();
}

class _VaultLockNeededScreenState extends State<VaultLockNeededScreen> {
  bool _opening = false;

  Future<void> _openSettings() async {
    setState(() => _opening = true);
    final opened = await widget.lock.openSecuritySettings();
    if (!mounted) return;
    setState(() => _opening = false);
    if (!opened) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('مش عارفين نفتح إعدادات الهاتف. افتحها بنفسك من '
              'الإعدادات ← الأمان ← قفل الشاشة.'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: SafiColors.background,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 6, 18, 10),
              child: Row(
                children: <Widget>[
                  IconButton(
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.arrow_forward_rounded),
                    color: SafiColors.text,
                  ),
                  const Text(
                    'الخزنة',
                    style: TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 28),
              child: Column(
                children: <Widget>[
                  const Icon(
                    Icons.lock_outline_rounded,
                    size: 44,
                    color: SafiColors.gold,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'لحماية الخزنة، فعّل رمز قفل الشاشة أو البصمة في '
                    'إعدادات الهاتف أولًا.',
                    textAlign: TextAlign.center,
                    style: SafiText.meta.copyWith(
                      fontSize: 14,
                      height: 1.7,
                      color: SafiColors.text,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    height: 46,
                    child: FilledButton(
                      onPressed: _opening ? null : _openSettings,
                      style: FilledButton.styleFrom(
                        backgroundColor: SafiColors.gold,
                        foregroundColor: SafiColors.background,
                      ),
                      child: Text(
                        _opening ? 'بنفتح الإعدادات…' : 'افتح إعدادات الهاتف',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text(
                      'رجوع',
                      style: TextStyle(
                        fontSize: 13,
                        color: SafiColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
          ],
        ),
      ),
    );
  }
}

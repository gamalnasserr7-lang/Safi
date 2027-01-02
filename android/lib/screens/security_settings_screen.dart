import 'package:material_ui/material_ui.dart';

import '../theme/app_theme.dart';

/// «إعدادات الأمان»: الخزنة بتتفتح بقفل الهاتف، ومفيش كلمة مرور جوه التطبيق.
///
/// سطر البريد الإلكتروني اللي كان في المرجع اتشال بطلب المستخدم، ومفيش
/// بديل ليه ولا مكان فاضي مكانه. المفتاح اللي كان بيفتح ويقفل كلمة مرور
/// الخزنة اتشال هو كمان، لأن كلمة المرور نفسها اتشالت: القفل بقى قفل
/// الشاشة.
class SecuritySettingsScreen extends StatelessWidget {
  const SecuritySettingsScreen({super.key});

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
                    'إعدادات الأمان',
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  const Spacer(),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(18, 4, 18, 14),
              child: Row(
                children: <Widget>[
                  Icon(Icons.lock_outline_rounded, size: 18, color: SafiColors.gold),
                  SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'الخزنة بتتفتح بقفل شاشة الهاتف أو البصمة.',
                      style: TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                        color: SafiColors.text,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 18),
              child: Text(
                'مفيش كلمة مرور خاصة بالتطبيق، ومفيش بريد ولا حساب. '
                'لو غيّرت قفل الشاشة من إعدادات الهاتف، القفل الجديد هو '
                'اللي بيفتح الخزنة.',
                style: TextStyle(
                  fontSize: 12,
                  height: 1.8,
                  color: SafiColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

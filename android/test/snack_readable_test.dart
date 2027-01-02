import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/theme/app_theme.dart';

/// «والكومنت اللي بيظهر اسود اسفل الشاشة تغير لونه ومكانه» — الشريط الأسود
/// تحت كان نصه بنفس لون خلفيته تقريبًا، فمش بيتقري. الاختبار ده بيقيس
/// التباين بالأرقام، وبيتأكد إن المكان م اتغيّرش (طلب المستخدم: نفس المكان).
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final light = math.max(la, lb);
  final dark = math.min(la, lb);
  return (light + 0.05) / (dark + 0.05);
}

void main() {
  test('نص الشريط مقروء على خلفيته (تباين ٤.٥ على الأقل)', () {
    final bar = safiSnackBar('الفيديو ده مافيهوش صوت أصلًا.');
    final text = bar.content as Text;
    final color = text.style?.color;
    final background = bar.backgroundColor;

    expect(color, isNotNull, reason: 'النص لازم يكون لونه مكتوب بالنص');
    expect(background, isNotNull, reason: 'الخلفية لازم تكون مكتوبة بالنص');
    expect(_contrast(color!, background!), greaterThanOrEqualTo(4.5));
  });

  test('المكان زي ما هو: عائم، ١٦ من الجناب و١٢ من تحت', () {
    final bar = safiSnackBar('رسالة');
    expect(bar.behavior, SnackBarBehavior.floating);
    expect(bar.margin, const EdgeInsets.fromLTRB(16, 0, 16, 12));
    expect(bar.shape, isA<RoundedRectangleBorder>());
  });

  testWidgets('الشريط بيظهر على الشاشة بنص مقروء', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          backgroundColor: SafiColors.background,
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => ScaffoldMessenger.of(context)
                  .showSnackBar(safiSnackBar('الفيديو ده مافيهوش صوت أصلًا.')),
              child: const Text('دوس'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('دوس'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    final shown = tester.widget<SnackBar>(find.byType(SnackBar));
    final text = tester.widget<Text>(
      find.descendant(of: find.byType(SnackBar), matching: find.textContaining('مافيهوش صوت')),
    );
    expect(
      _contrast(text.style!.color!, shown.backgroundColor!),
      greaterThanOrEqualTo(4.5),
    );
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/models/shield_settings.dart';
import 'package:safi_app/services/shield_filter.dart';
import 'package:safi_app/services/shield_pin.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/shield_blocked_view.dart';
import 'package:safi_app/widgets/shield_settings_section.dart';

void main() {
  group('إعدادات الدرع', () {
    test('الافتراضي: مفتوح وبلا رقم', () {
      const settings = ShieldSettings();
      expect(settings.enabled, isTrue);
      expect(settings.hasPin, isFalse);
      expect(ShieldSettings.fromJson(null).enabled, isTrue);
    });

    test('قيمة بايظة = مفتوح (الأمان مش بيتقفل بالغلط)', () {
      expect(ShieldSettings.fromJson(<String, dynamic>{'enabled': 'لا'}).enabled,
          isTrue);
      expect(ShieldSettings.fromJson(<String, dynamic>{'enabled': 0}).enabled,
          isTrue);
      expect(
        ShieldSettings.fromJson(<String, dynamic>{'enabled': false}).enabled,
        isFalse,
      );
    });

    test('الحفظ والقراءة بالـPIN', () {
      final pin = ShieldPin.create('1234');
      final saved = ShieldSettings(enabled: false, pin: pin);
      final back = ShieldSettings.fromJson(saved.toJson());
      expect(back.enabled, isFalse);
      expect(back.pin!.verify('1234'), isTrue);
      expect(back.copyWith(clearPin: true).hasPin, isFalse);
    });

    test('متى الـPIN مطلوب', () {
      final withPin = ShieldSettings(pin: ShieldPin.create('1234'));
      expect(
        needsPinFor(settings: withPin, turningOff: true, changingPin: false),
        isTrue,
      );
      expect(
        needsPinFor(settings: withPin, turningOff: false, changingPin: true),
        isTrue,
      );
      // التشغيل مش محتاج رقم.
      expect(
        needsPinFor(settings: withPin, turningOff: false, changingPin: false),
        isFalse,
      );
      // بلا رقم: مفيش قفل أصلًا.
      expect(
        needsPinFor(
          settings: const ShieldSettings(),
          turningOff: true,
          changingPin: true,
        ),
        isFalse,
      );
    });

    test('رسائل الخطأ عربية وواضحة', () {
      expect(pinWrongMessage(), contains('مظبوط'));
      expect(pinWrongMessage(cooldownSeconds: 12), contains('12'));
      expect(pinCooldownMessage(30), contains('30'));
    });
  });

  group('شاشة اتقِ الله', () {
    Widget host(Widget child) => MaterialApp(
          theme: buildTheme(),
          home: Scaffold(body: child),
        );

    testWidgets('بتعرض العنوان والآية والرجوع', (tester) async {
      var backed = 0;
      await tester.pumpWidget(host(ShieldBlockedView(
        onBack: () => backed += 1,
        reason: ShieldReason.term,
      )));
      expect(find.text('اتقِ الله'), findsOneWidget);
      expect(find.text(shieldAyah), findsOneWidget);
      expect(find.text(shieldAyahSource), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('shield-back')));
      expect(backed, 1);
    });

    testWidgets('الآية بالرسم العثماني المعتمد', (tester) async {
      // التحقق حرف بحرف: مفيش همزة ولا حرف ناقص.
      expect(shieldAyah, 'قُل لِّلْمُؤْمِنِينَ يَغُضُّوا مِنْ أَبْصَارِهِمْ وَيَحْفَظُوا فُرُوجَهُمْ');
      expect(shieldAyah.contains('يغضوا'), isFalse);
    });

    testWidgets('سبب الحجب بيتغيّر في الشرح', (tester) async {
      await tester.pumpWidget(host(ShieldBlockedView(
        onBack: () {},
        reason: ShieldReason.domain,
      )));
      final note = tester.widget<Text>(
        find.byKey(const ValueKey<String>('shield-note')),
      );
      expect(note.data, contains('الرابط'));
    });
  });

  group('قسم الدرع في الإعدادات', () {
    testWidgets('إطفاء الدرع من غير رقم بيحصل على طول', (tester) async {
      ShieldSettings? saved;
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: StatefulBuilder(
            builder: (context, setState) => ShieldSettingsSection(
              settings: const ShieldSettings(),
              onChanged: (next) async {
                saved = next;
                setState(() {});
              },
            ),
          ),
        ),
      ));
      expect(find.text('درع صافي'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey<String>('shield-toggle')));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.enabled, isFalse);
    });

    testWidgets('مع رقم: الإطفاء بيفتح شاشة الرقم ومابيحصلش قبل الصح',
        (tester) async {
      ShieldSettings? saved;
      final settings = ShieldSettings(pin: ShieldPin.create('1234'));
      await tester.pumpWidget(MaterialApp(
        theme: buildTheme(),
        home: Scaffold(
          body: ShieldSettingsSection(
            settings: settings,
            onChanged: (next) async => saved = next,
          ),
        ),
      ));
      await tester.tap(find.byKey(const ValueKey<String>('shield-toggle')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey<String>('shield-pin-field')), findsOneWidget);
      // رقم غلط: مفيش حفظ.
      await tester.enterText(
        find.byKey(const ValueKey<String>('shield-pin-field')),
        '9999',
      );
      await tester.tap(find.byKey(const ValueKey<String>('shield-pin-ok')));
      await tester.pumpAndSettle();
      expect(saved, isNull);
      expect(find.textContaining('مش مظبوط'), findsOneWidget);
      // الرقم الصح: بيحفظ.
      await tester.enterText(
        find.byKey(const ValueKey<String>('shield-pin-field')),
        '1234',
      );
      await tester.tap(find.byKey(const ValueKey<String>('shield-pin-ok')));
      await tester.pumpAndSettle();
      expect(saved, isNotNull);
      expect(saved!.enabled, isFalse);
    });
  });
}

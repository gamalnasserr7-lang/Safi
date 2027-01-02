import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';

/// ألوان صافي: ذهبي دافي على فحمي، بلمسة زجاج.
class SafiColors {
  static const background = Color(0xFF0A0B0D);
  static const surface = Color(0xFF14161A);
  static const surfaceAlt = Color(0xFF1B1E23);
  static const line = Color(0xFF2A2C30);

  /// حدود وخلفيات الكروت الزجاجية.
  static const edge = Color(0x17FFFFFF);
  static const glass = Color(0x0DFFFFFF);
  static const glassStrong = Color(0x1AFFFFFF);

  static const text = Color(0xFFF4F0E8);
  static const muted = Color(0xFF8D887F);
  static const gold = Color(0xFFE4B65C);
  static const goldDim = Color(0x24E4B65C);
  static const green = Color(0xFF7FD1AE);
  static const red = Color(0xFFE0736B);

  /// وهج الذهب اللي فوق الشاشة الرئيسية.
  static const glow = Color(0x2EE4B65C);
}

/// شريط الرسائل القصير اللي بيطلع تحت الشاشة.
///
/// مكانه وحجمه ثابتين (عائم، ١٦ من الجناب، ١٢ من تحت)، واللون مكتوب
/// بالنص: النص كان بياخد لون الثيم الافتراضي الغامق على خلفية غامقة،
/// فالرسالة كانت بتطلع سودة على سودة ومش بتتقري.
SnackBar safiSnackBar(
  String message, {
  Duration duration = const Duration(milliseconds: 1800),
  SnackBarAction? action,
}) {
  return SnackBar(
    content: Text(
      message,
      style: const TextStyle(fontSize: 12.5, color: SafiColors.text),
    ),
    backgroundColor: SafiColors.surfaceAlt,
    behavior: SnackBarBehavior.floating,
    duration: duration,
    elevation: 0,
    margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(12),
    ),
    action: action,
  );
}

/// أنصاف الأقطار المستخدمة في كل الشاشات.
class SafiRadius {
  static const card = 22.0;
  static const small = 12.0;
  static const chip = 999.0;
}

/// أنماط النص الأساسية، عشان الشاشات كلها تتكلم بنفس اللغة.
class SafiText {
  static const title = TextStyle(
    fontSize: 26,
    fontWeight: FontWeight.w800,
    color: SafiColors.text,
    height: 1.2,
  );
  static const section = TextStyle(
    fontSize: 17,
    fontWeight: FontWeight.w800,
    color: SafiColors.text,
  );
  static const cardTitle = TextStyle(
    fontSize: 15.5,
    fontWeight: FontWeight.w700,
    color: SafiColors.text,
    height: 1.35,
  );
  static const meta = TextStyle(
    fontSize: 12,
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
    fontWeight: FontWeight.w500,
    color: SafiColors.muted,
    height: 1.5,
  );
  static const label = TextStyle(
    fontSize: 12.5,
    fontWeight: FontWeight.w700,
    color: SafiColors.muted,
  );
  static const percent = TextStyle(
    fontSize: 18,
    fontWeight: FontWeight.w800,
    color: SafiColors.gold,
    height: 1.1,
    // أرقام بعرض واحد: النسبة بتتغيّر كل ثانية، والعرض الثابت بيمنع
    // الاهتزاز وبيوفّر مساحة على ٣٦٠dp.
    fontFeatures: <FontFeature>[FontFeature.tabularFigures()],
  );
}

/// خلفية الصفحة: تدرّج واحد، وهج ذهبي فوق، ومن غير أي صور.
class SafiBackground extends StatelessWidget {
  const SafiBackground({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: RadialGradient(
          center: Alignment(0.15, -1.15),
          radius: 1.6,
          colors: [Color(0xFF241C11), SafiColors.background, Color(0xFF07080A)],
          stops: [0.0, 0.42, 1.0],
        ),
      ),
      child: child,
    );
  }
}

/// كارت زجاجي بحدود رفيعة: الأساس اللي كل حاجة بتتقعد عليه.
class SafiCard extends StatelessWidget {
  const SafiCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(14),
    this.radius = SafiRadius.card,
    this.margin,
    this.highlight = false,
  });

  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final EdgeInsets? margin;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: padding,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [SafiColors.glassStrong, SafiColors.glass],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: highlight ? SafiColors.gold.withValues(alpha: 0.32) : SafiColors.edge),
      ),
      child: child,
    );
  }
}

/// سلسلة الخطوط اللي التطبيق بيعتمد عليها.
///
/// العربي الأول، وبعده عيلة فيها اللاتيني والرموز (· — % / الأقواس) اللي
/// خط Noto Sans Arabic المرفق مفيهاش. من غير السلسلة دي، البديل بيجي من
/// النظام: نفس العنوان ممكن يطلع بشكل على جهاز وشكل تاني على جهاز، وعلى
/// إعداد خطوط غريب يطلع مربع. كده السلسلة بتاعتنا مش بتاعة الجهاز.
const List<String> kFontFallback = <String>['Roboto', 'Noto Sans', 'Droid Sans'];

/// بيحط عيلة الخط العربي والاحتياطي على كل نمط في الثيم، مش على بعضهم.
TextTheme _safiTextTheme(TextTheme base) {
  TextStyle? put(TextStyle? style) => style?.copyWith(
    fontFamily: 'Noto Sans Arabic',
    fontFamilyFallback: kFontFallback,
  );
  return base.copyWith(
    displayLarge: put(base.displayLarge),
    displayMedium: put(base.displayMedium),
    displaySmall: put(base.displaySmall),
    headlineLarge: put(base.headlineLarge),
    headlineMedium: put(base.headlineMedium),
    headlineSmall: put(base.headlineSmall),
    titleLarge: put(base.titleLarge),
    titleMedium: put(base.titleMedium),
    titleSmall: put(base.titleSmall),
    bodyLarge: put(base.bodyLarge),
    bodyMedium: put(base.bodyMedium),
    bodySmall: put(base.bodySmall),
    labelLarge: put(base.labelLarge),
    labelMedium: put(base.labelMedium),
    labelSmall: put(base.labelSmall),
  );
}

ThemeData buildTheme() {
  final base = ThemeData.dark(useMaterial3: true);
  return base.copyWith(
    scaffoldBackgroundColor: SafiColors.background,
    colorScheme: base.colorScheme.copyWith(
      primary: SafiColors.gold,
      secondary: SafiColors.gold,
      surface: SafiColors.surface,
    ),
    textTheme: _safiTextTheme(
      base.textTheme.apply(
        bodyColor: SafiColors.text,
        displayColor: SafiColors.text,
      ),
    ),
    // أزرار Material بتاخد نمطها من primaryTextTheme، فبياخد السلسلة كمان.
    primaryTextTheme: _safiTextTheme(base.primaryTextTheme),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      centerTitle: false,
    ),
    // Ripple أخف من Sparkle على الأجهزة الضعيفة، فالتفاعل بيحس أسرع.
    splashFactory: InkRipple.splashFactory,
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: <TargetPlatform, PageTransitionsBuilder>{
        TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
      },
    ),
  );
}

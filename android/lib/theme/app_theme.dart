import 'package:flutter/material.dart';

/// ألوان صافي: ذهبي على فحمي أخضر.
class SafiColors {
  static const background = Color(0xFF0A0D0C);
  static const surface = Color(0xFF17181A);
  static const surfaceAlt = Color(0xFF1F2124);
  static const line = Color(0xFF2A2C30);
  static const text = Color(0xFFF4F5F7);
  static const muted = Color(0xFF8D9096);
  static const gold = Color(0xFFFFC61A);
  static const goldDim = Color(0x24FFC61A);
  static const green = Color(0xFF34D399);
  static const red = Color(0xFFF87171);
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
    textTheme: base.textTheme.apply(
      bodyColor: SafiColors.text,
      displayColor: SafiColors.text,
      fontFamily: 'Noto Sans Arabic',
    ),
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

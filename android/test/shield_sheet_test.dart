import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/shield_bridge.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/shield_sheet.dart';

Widget host() => MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: Column(
              children: [
                TextButton(
                  onPressed: () => showShieldModeSheet(
                    context,
                    installed: true,
                    audioOnly: false,
                  ),
                  child: const Text('متسطب'),
                ),
                TextButton(
                  onPressed: () => showShieldModeSheet(
                    context,
                    installed: false,
                    audioOnly: false,
                  ),
                  child: const Text('مش متسطب'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

void main() {
  testWidgets('متسطب: تلات أوضاع والاختيار بيرجع', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('متسطب'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('shield-sheet')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-mode-music_only')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-mode-blur_only')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-mode-both')), findsOneWidget);
  });

  testWidgets('متسطب وكارت صوت: وضع واحد بس', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: buildTheme(),
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () => showShieldModeSheet(
              context,
              installed: true,
              audioOnly: true,
            ),
            child: const Text('صوت'),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('صوت'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('shield-mode-music_only')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-mode-blur_only')), findsNothing);
  });

  testWidgets('مش متسطب: معلومات و«قريبًا» بدل رابط مخترع', (tester) async {
    await tester.pumpWidget(host());
    await tester.tap(find.text('مش متسطب'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey<String>('shield-info-sheet')), findsOneWidget);
    expect(find.text(shieldNotInstalledTitle), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-coming-soon')), findsOneWidget);
    expect(find.byKey(const ValueKey<String>('shield-release-open')), findsNothing);
  });
}

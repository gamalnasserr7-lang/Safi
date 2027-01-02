import 'dart:io';
import 'dart:ui' as ui;

import 'package:material_ui/material_ui.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('mini', (tester) async {
    final key = GlobalKey();
    await tester.pumpWidget(RepaintBoundary(
      key: key,
      child: const MaterialApp(home: Scaffold(body: Center(child: Text('مرحبا')))),
    ));
    await tester.pump(const Duration(milliseconds: 50));
    final boundary = key.currentContext!.findRenderObject()! as RenderRepaintBoundary;
    await tester.runAsync(() async {
      final image = await boundary.toImage(pixelRatio: 2.0);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      File('/tmp/mini.png').writeAsBytesSync(bytes!.buffer.asUint8List());
      // ignore: avoid_print
      print('PNG bytes=${bytes.lengthInBytes}');
    });
  });
}

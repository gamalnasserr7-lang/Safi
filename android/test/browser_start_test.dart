import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/widgets/browser_chrome.dart';

void main() {
  group('صفحة بداية المتصفح', () {
    test('عنوان ناقص بيتحوّل لـhttps', () {
      expect(BrowserStartPanelState.normalize('example.com'), 'https://example.com');
      expect(BrowserStartPanelState.normalize('  youtube.com/watch?v=1 '),
          'https://youtube.com/watch?v=1');
    });

    test('عنوان كامل بيتسيب زي ما هو', () {
      expect(BrowserStartPanelState.normalize('https://m.facebook.com/'), 'https://m.facebook.com/');
      expect(BrowserStartPanelState.normalize('http://example.com'), 'http://example.com');
    });

    test('الفاضي والمرفوض بيرجعوا null', () {
      expect(BrowserStartPanelState.normalize(''), isNull);
      expect(BrowserStartPanelState.normalize('   '), isNull);
      expect(BrowserStartPanelState.normalize('intent://x#Intent;end'), isNull);
      expect(BrowserStartPanelState.normalize('javascript:alert(1)'), isNull);
      expect(BrowserStartPanelState.normalize('https://rr1.googlevideo.com/videoplayback?itag=18'), isNull);
    });
  });

  testWidgets('الكتابة والضغط على «افتح» بيبعتوا العنوان', (tester) async {
    String? opened;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: BrowserStartPanel(onSubmit: (url) => opened = url)),
        ),
      ),
    );

    expect(find.text('افتح أي موقع'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'vimeo.com');
    await tester.tap(find.text('افتح'));
    await tester.pump();
    expect(opened, 'https://vimeo.com');
  });

  testWidgets('حقل فاضي مايعملش حاجة', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: BrowserStartPanel(onSubmit: (_) => calls++)),
        ),
      ),
    );
    await tester.tap(find.text('افتح'));
    await tester.pump();
    expect(calls, 0);
  });

}

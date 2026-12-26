import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/app.dart';

void main() {
  testWidgets('الرئيسية بتعرض الاسم وحقل البحث', (tester) async {
    await tester.pumpWidget(const SafiApp());
    await tester.pump();

    expect(find.text('Safi'), findsOneWidget);
    expect(find.text('صافي · تنزيل نضيف من غير إعلانات'), findsOneWidget);
    expect(find.text('عرض المواقع'), findsOneWidget);
    expect(find.text('الصق رابط للبدء'), findsOneWidget);
  });

  testWidgets('التنقل السفلي بيفتح المكتبة والإعدادات', (tester) async {
    await tester.pumpWidget(const SafiApp());
    await tester.pump();

    await tester.tap(find.text('المكتبة'));
    await tester.pump();
    expect(find.text('مفيش تنزيلات لسه'), findsOneWidget);

    await tester.tap(find.text('الإعدادات'));
    await tester.pump();
    expect(find.text('الجودة الافتراضية'), findsOneWidget);
    expect(find.text('حجب المواقع غير اللائقة'), findsNothing);
  });
}

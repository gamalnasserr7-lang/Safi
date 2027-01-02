import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/contact_links.dart';
import 'package:safi_app/widgets/contact_sheet.dart';

/// نقطة التواصل: رقم واحد على واتساب، وشيت فيه سطر واحد بس.
///
/// المهم هنا إن الرقم يفضل صح، وإن الشيت مايعرضش طريق تاني مابقاش موجود.
void main() {
  test('whatsapp target is the developer number', () {
    expect(ContactLinks.whatsapp, 'https://wa.me/201029306603');
    expect(ContactLinks.whatsappTarget.url, 'https://wa.me/201029306603');
  });

  testWidgets('the sheet offers whatsapp only', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: ContactSheet())),
    );
    await tester.pumpAndSettle();
    expect(find.text('واتساب'), findsOneWidget);
    expect(find.text('تيليجرام'), findsNothing);
    expect(find.textContaining('t.me'), findsNothing);
  });
}

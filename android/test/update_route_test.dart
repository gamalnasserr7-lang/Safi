import 'package:flutter_test/flutter_test.dart';
import 'package:safi_app/services/update_route.dart';

/// مسار فتح التطبيق من إشعار التحديث: الترجمة من نص أندرويد لتاب ولمحة.
///
/// المنطق ده هو اللي بيخلي الدوسة على الإشعار تودّي على صف التحديث على طول،
/// فأي غلط فيه معناه إن الإشعار بيفتح التطبيق على تاب التنزيل.
void main() {
  group('UpdateRoute.tabFor', () {
    test('update route opens the settings tab', () {
      expect(UpdateRoute.tabFor('update'), 2);
    });

    test('downloads route opens the downloads tab', () {
      expect(UpdateRoute.tabFor('downloads'), 0);
    });

    test('unknown or missing route opens nothing', () {
      expect(UpdateRoute.tabFor(null), isNull);
      expect(UpdateRoute.tabFor(''), isNull);
      expect(UpdateRoute.tabFor('settings'), isNull);
    });

    test('surrounding spaces are ignored', () {
      expect(UpdateRoute.tabFor('  update  '), 2);
    });
  });

  group('UpdateRoute.focusesUpdate', () {
    test('only the update route asks for the highlight', () {
      expect(UpdateRoute.focusesUpdate('update'), isTrue);
      expect(UpdateRoute.focusesUpdate('downloads'), isFalse);
      expect(UpdateRoute.focusesUpdate(null), isFalse);
    });
  });
}

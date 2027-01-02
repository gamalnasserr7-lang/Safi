import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/format_utils.dart';

void main() {
  test('كود مركّب زي ar_AR مايطلعش في اسم الملف كـ ar_ar', () {
    expect(subtitleFileName('فيديو تجربة', 'ar_AR'), 'فيديو تجربة.ar.srt');
    expect(subtitleFileName('فيديو تجربة', 'pt-BR'), 'فيديو تجربة.pt.srt');
    expect(subtitleFileName('فيديو تجربة', 'ar'), 'فيديو تجربة.ar.srt');
  });

  test('كود فاضي: الاسم من غير لغة', () {
    expect(subtitleFileName('فيديو', ''), 'فيديو.srt');
  });
}

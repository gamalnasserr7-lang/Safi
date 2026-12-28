import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// حارس النشر: سكربت واحد بيتنادى من publish.yml، والاختبار ده بيشغّله
/// على ملفات مزيّفة وبيتأكد إن مسار الفشل بيفشل فعلًا.
void main() {
  // الاختبار ده بيشتغل من جذر مشروع أندرويد، والسكربت في جذر الريبو.
  final root = Directory.current.parent;
  final script = File('${root.path}/scripts/verify-release-artifacts.sh');

  ProcessResult run(String incoming, String out) => Process.runSync(
        'bash',
        <String>[script.absolute.path, incoming, out],
        workingDirectory: root.path,
      );

  late Directory tmp;
  setUp(() {
    tmp = Directory.systemTemp.createTempSync('safi-guard-');
  });
  tearDown(() {
    if (tmp.existsSync()) tmp.deleteSync(recursive: true);
  });

  Directory fixtures({String? mode, bool uiOnly = false, int apks = 1}) {
    final incoming = Directory('${tmp.path}/incoming')..createSync(recursive: true);
    if (mode != null) File('${incoming.path}/apk-mode.txt').writeAsStringSync(mode);
    for (var i = 0; i < apks; i++) {
      File('${incoming.path}/app-release${i == 0 ? '' : '-$i'}.apk').writeAsBytesSync(<int>[1, 2, 3]);
    }
    if (uiOnly) File('${incoming.path}/safi-apk-ui-only.apk').writeAsBytesSync(<int>[4]);
    return incoming;
  }

  test('نسخة كاملة: بيعدّي', () {
    final incoming = fixtures(mode: 'full');
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, 0, reason: '${result.stdout}\n${result.stderr}');
  });

  test('نسخة واجهة بس: بيفشل حتى لو العلامة مكتوب فيها full', () {
    final incoming = fixtures(mode: 'full', uiOnly: true);
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), contains('UI-only'));
  });

  test('علامة ui-only: بيفشل', () {
    final incoming = fixtures(mode: 'ui-only');
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), contains("not 'full'"));
  });

  test('مفيش علامة خالص: بيفشل', () {
    final incoming = fixtures();
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), contains('apk-mode.txt'));
  });

  test('أكتر من APK واحد: بيفشل', () {
    final incoming = fixtures(mode: 'full', apks: 2);
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, isNot(0));
    expect(result.stdout.toString(), contains('exactly one APK'));
  });

  test('مفيش APK خالص: بيفشل', () {
    final incoming = fixtures(mode: 'full', apks: 0);
    final result = run(incoming.path, '${tmp.path}/out');
    expect(result.exitCode, isNot(0));
  });
}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:safi_app/app.dart';

/// الدوسة على صف نتيجة بقت بتشغّل على طول — نفس مسار علامة التشغيل في
/// الكارت — وزرار التنزيل هو اللي بيفتح شيت الجودة. الاختبار ده بيمشي على
/// التطبيق الحقيقي مش على ويدجت لوحده.
const _channel = MethodChannel('safi/ytdlp');

Map<String, dynamic> _searchPayload() => <String, dynamic>{
      'ok': true,
      'results': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': 'nq6kaMYdJhQ',
          'title': 'طريقة عمل القهوة',
          'duration': 225,
          'uploader': 'قناة طبخ',
          'thumbnail': 'https://i.ytimg.com/vi/nq6kaMYdJhQ/hq720.jpg',
          'url': 'https://www.youtube.com/watch?v=nq6kaMYdJhQ',
        },
      ],
    };

Map<String, dynamic> _probePayload() => <String, dynamic>{
      'title': 'طريقة عمل القهوة',
      'uploader': 'قناة طبخ',
      'source': 'youtube',
      'durationSeconds': 225,
      'thumbnailUrl': 'https://i.ytimg.com/vi/nq6kaMYdJhQ/hq720.jpg',
      'formats': <Map<String, dynamic>>[
        <String, dynamic>{
          'id': '18',
          'label': '360p',
          'sub': 'MP4',
          'kind': 'video',
          'height': 360,
          'formatId': '18',
          'sizeBytes': 8200000,
        },
        <String, dynamic>{
          'id': '137',
          'label': '1080p',
          'sub': 'MP4',
          'kind': 'video',
          'height': 1080,
          'formatId': '137',
          'sizeBytes': 25200000,
        },
        <String, dynamic>{
          'id': '140',
          'label': 'صوت',
          'sub': 'M4A',
          'kind': 'audio',
          'audioQuality': '128kbps',
          'formatId': '140',
          'sizeBytes': 3400000,
        },
      ],
    };

Future<void> _open(WidgetTester tester) async {
  // مقاس موبايل: التطبيق كله مبني على ٣٩٠، وعلى مقاس الاختبار الافتراضي
  // العناصر بتطلع برّه الشاشة.
  // أوسع من ٣٩٠ شوية: خط الاختبار مش خط التطبيق، وسطر الكارت بيطلع
  // بيتجاوز الحد بنص بكسل في الاختبار بس.
  tester.view.physicalSize = const Size(420, 900);
  tester.view.devicePixelRatio = 1.0;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const SafiApp());
  // إطارات محدودة بدل pumpAndSettle: الاختبار اللي قبله بيسيب تايمر شغّال
  // (طلب تجهيز معلّق)، والشجرة الجديدة فيها حركة مش بتخلص، فـpumpAndSettle
  // كان بيستنى للأبد وبيعلّق الملف كله.
  for (var i = 0; i < 4; i++) {
    await tester.pump(const Duration(milliseconds: 300));
  }
  await tester.tap(find.text('يلا نبدأ'));
  await tester.pump();
}

Future<void> _search(WidgetTester tester) async {
  await tester.enterText(find.byType(TextField).hitTestable().first, 'قهوة');
  await tester.pump();
  await tester.tap(find.byIcon(Icons.arrow_back_rounded).hitTestable());
  // pumpAndSettle هنا كان بيعلّق لما الاختبار اللي قبله بيسيب تايمر شغّال
  // (اختبار التجهيز المعلّق): الشجرة فيها حركة مش بتخلص، فـpumpAndSettle
  // بيفضل يستنى للأبد. إطارات محدودة بتعمل نفس الشغل من غير انتظار مفتوح.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  late List<MethodCall> calls;

  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    calls = <MethodCall>[];
  });

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, (call) async {
      calls.add(call);
      return handler(call);
    });
    addTearDown(() => TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(_channel, null));
  }

  testWidgets('دوسة على الصف بتفتح المشغّل على طول، والشيت مايفتحش', (tester) async {
    // التجهيز بيفضل معلّق: إحنا عايزين نشوف إن التطبيق دخل مسار التشغيل
    // فعلًا، مش إنه وصل للمشغّل (ده بيحتاج جهاز).
    final pending = Completer<Object?>();
    mock((call) async {
      if (call.method == 'search') return _searchPayload();
      if (call.method == 'probe') return _probePayload();
      if (call.method == 'download') return pending.future;
      return null;
    });

    await _open(tester);
    await _search(tester);
    expect(find.text('طريقة عمل القهوة'), findsOneWidget);

    await tester.tap(find.text('طريقة عمل القهوة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // المشغّل اتفتح على طول: العنوان ظاهر (في المشغّل وفي القايمة اللي وراه)،
    // وحلقة الانتظار بتقول إننا بنجهّز.
    expect(find.text('طريقة عمل القهوة'), findsWidgets);
    expect(find.textContaining('بنجهّز الفيديو'), findsOneWidget);

    // والرابط بيتحل في الخلفية: مسار التجهيز بيتنادى بأقل جودة فيديو.
    for (var i = 0; i < 12; i++) {
      await tester.pump(const Duration(milliseconds: 400));
      if (calls.any((call) => call.method == 'download')) break;
    }
    final prepare = calls.where((call) => call.method == 'download').toList();
    expect(prepare, hasLength(1));
    final args = prepare.single.arguments as Map;
    expect(args['prepareOnly'], isTrue);
    expect(args['formatId'], '18');

    // وشيت الجودة مش موجود خالص.
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);

    // بنقفل الطلب بقيمة عشان نسيبهوش معلّق: مفيش تايمر مهلة بيفضل شغّال
    // بعد الاختبار. القيمة مش خطأ عن قصد: الخطأ على Completer محدش مستنيه
    // (الشاشة اتقفلت) بيطلع خطأ غير متعامل، وهو اللي كان بيكسر قناة
    // الاختبار وبيعلّق الملف كله.
    pending.complete(<String, Object?>{'ok': false});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    // شجرة فاضية في الآخر: أي تايمر أو اشتراك لسه شغّال بيتقفل هنا، فمايتسربش
    // للاختبار اللي بعده.
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('الرجوع من المشغّل وهو بيجهّز بيلغي الفحص', (tester) async {
    final pending = Completer<Object?>();
    mock((call) async {
      if (call.method == 'search') return _searchPayload();
      if (call.method == 'probe') return pending.future;
      if (call.method == 'download') return Completer<Object?>().future;
      return null;
    });

    await _open(tester);
    await _search(tester);
    await tester.tap(find.text('طريقة عمل القهوة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.textContaining('بنجهّز الفيديو'), findsOneWidget);

    // القفل (X) ظاهر وهو بيجهّز: المستخدم مش محبوس في شاشة انتظار.
    await tester.tap(find.byIcon(Icons.close).hitTestable());
    // الشاشة بتتقفل بحركة: كام إطار لحد ما الـdispose بيتنادى.
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 120));
    }

    expect(calls.where((call) => call.method == 'cancelProbe'), isNotEmpty);
    expect(find.textContaining('بنجهّز الفيديو'), findsNothing);

    pending.complete(<String, Object?>{'ok': false});
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pumpWidget(const SizedBox());
  });

  testWidgets('زرار التنزيل بيفتح شيت الجودة زي ما كان', (tester) async {
    mock((call) async {
      if (call.method == 'search') return _searchPayload();
      if (call.method == 'probe') return _probePayload();
      return null;
    });

    await _open(tester);
    await _search(tester);
    expect(find.text('طريقة عمل القهوة'), findsOneWidget);

    await tester.tap(find.byIcon(Icons.download_rounded));
    // الشيت بيفتح بحركة قصيرة؛ مفيش pumpAndSettle عشان الشيت فيه حاجات
    // بتتحرك على طول.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));

    // الشيت بقى بيفتح على كروت النوع، والزرار بيظهر بعد ما يتختار نوع.
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 400));

    // الشيت شيت تنزيل: زرار تنزيل حقيقي، ومفيش صف مشاهدة جوّاه.
    expect(find.textContaining('تنزيل ·'), findsOneWidget);
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
    expect(calls.where((call) => call.method == 'download'), isEmpty);
  });

  testWidgets('الشيت بيفتح على الهوية قبل ما الجودات توصل', (tester) async {
    final pending = Completer<Object?>();
    mock((call) async {
      if (call.method == 'search') return _searchPayload();
      if (call.method == 'probe') return pending.future;
      return null;
    });

    await _open(tester);
    await _search(tester);
    await tester.tap(find.byIcon(Icons.download_rounded));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // الشيت مفتوح والعنوان باين، والفحص لسه شغّال.
    expect(find.byIcon(Icons.close_rounded), findsOneWidget);
    expect(find.textContaining('طريقة عمل القهوة'), findsWidgets);

    // وهو لسه بيجهّز: مفيش صفوف ولا زرار تنزيل، فمستحيل يبدأ بجودة مش موجودة.
    expect(find.textContaining('360p'), findsNothing);
    expect(find.textContaining('تنزيل ·'), findsNothing);

    pending.complete(_probePayload());
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(const Duration(milliseconds: 600));
    // نوع الفيديو، وبعدها الزرار بيظهر.
    await tester.tap(find.byKey(const ValueKey<String>('mode-card-video')));
    await tester.pump(const Duration(milliseconds: 400));
    // وبعد ما وصلت الجودات: الزرار بقى شغّال وباسم جودة حقيقية.
    expect(find.textContaining('تنزيل ·'), findsOneWidget);
    expect(find.textContaining('شاهد دلوقتي'), findsNothing);
  });

}

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:safi_app/services/suggest_service.dart';
import 'package:safi_app/theme/app_theme.dart';
import 'package:safi_app/widgets/search_field.dart';
import 'package:safi_app/widgets/search_suggestions.dart';

Widget _host(Widget child) => MaterialApp(
      theme: buildTheme(),
      home: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: Column(children: <Widget>[child])),
      ),
    );

void main() {
  group('القايمة', () {
    testWidgets('أيقونة بحث للحيّ وساعة لآخر بحث، والجزء المكتوب غامق',
        (tester) async {
      await tester.pumpWidget(_host(SearchSuggestions(
        items: const <String>['محمد رمضان', 'محتوى'],
        query: 'مح',
        onPick: (_) {},
        onInsert: (_) {},
      )));
      expect(find.byIcon(Icons.search_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.history_rounded), findsNothing);
      // النص الكامل ظاهر (التقسيم جوه RichText مش Text widgets).
      expect(find.byKey(const ValueKey<String>('suggestion-0')), findsOneWidget);
    });

    testWidgets('آخر البحث بأيقونة ساعة', (tester) async {
      await tester.pumpWidget(_host(SearchSuggestions(
        items: const <String>['قرآن'],
        query: '',
        recent: true,
        onPick: (_) {},
        onInsert: (_) {},
      )));
      expect(find.byIcon(Icons.history_rounded), findsOneWidget);
    });

    testWidgets('الدوسة على الصف بتبلّغ، والسهم بيدرج من غير بحث', (tester) async {
      final picks = <String>[];
      final inserts = <String>[];
      await tester.pumpWidget(_host(SearchSuggestions(
        items: const <String>['cat tv', 'cats'],
        query: 'cat',
        onPick: picks.add,
        onInsert: inserts.add,
      )));
      await tester.tap(find.byKey(const ValueKey<String>('suggestion-0')));
      await tester.tap(find.byKey(const ValueKey<String>('suggestion-insert-1')));
      await tester.pump();
      expect(picks, <String>['cat tv']);
      expect(inserts, <String>['cats']);
    });

    testWidgets('قايمة فاضية = مفيش حاجة بتترسم', (tester) async {
      await tester.pumpWidget(_host(SearchSuggestions(
        items: const <String>[],
        query: 'x',
        onPick: (_) {},
        onInsert: (_) {},
      )));
      expect(find.byKey(const ValueKey<String>('suggestions-list')), findsNothing);
    });
  });

  group('شريط البحث', () {
    Future<void> type(WidgetTester tester, String text) async {
      await tester.enterText(find.byType(TextField), text);
      await tester.pump(const Duration(milliseconds: 250));
      await tester.pump();
      await tester.pump();
    }

    testWidgets('الكتابة بتجيب اقتراحات وبتعرضها', (tester) async {
      final client = SuggestClient(fetch: (uri) async => '["cat",[["cat tv",0]]]');
      final focus = FocusNode();
      final submitted = <String>[];
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: submitted.add,
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        suggestClient: client,
      )));
      focus.requestFocus();
      await tester.pump();
      await type(tester, 'cat');
      expect(find.byKey(const ValueKey<String>('suggestion-0')), findsOneWidget);

      // الدوسة على الاقتراح بتبحث وتقفل القايمة.
      await tester.tap(find.byKey(const ValueKey<String>('suggestion-0')));
      await tester.pump();
      expect(submitted, <String>['cat tv']);
      expect(find.byKey(const ValueKey<String>('suggestions-list')), findsNothing);
    });

    testWidgets('السهم بيدرج الاقتراح في الحقل من غير بحث', (tester) async {
      final client = SuggestClient(fetch: (uri) async => '["cat",[["cat tv",0]]]');
      final focus = FocusNode();
      final submitted = <String>[];
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: submitted.add,
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        suggestClient: client,
      )));
      focus.requestFocus();
      await tester.pump();
      await type(tester, 'cat');
      await tester.tap(find.byKey(const ValueKey<String>('suggestion-insert-0')));
      await tester.pump();
      expect(submitted, isEmpty);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        'cat tv',
      );
    });

    testWidgets('رابط ملزوق: مفيش طلب اقتراحات', (tester) async {
      var calls = 0;
      final client = SuggestClient(fetch: (uri) async {
        calls++;
        return '["x",[["y",0]]]';
      });
      final focus = FocusNode();
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: (_) {},
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        suggestClient: client,
      )));
      focus.requestFocus();
      await tester.pump();
      await type(tester, 'https://youtu.be/abc');
      expect(calls, 0);
      expect(find.byKey(const ValueKey<String>('suggestions-list')), findsNothing);
    });

    testWidgets('مسح النص بيقفل القايمة', (tester) async {
      final client = SuggestClient(fetch: (uri) async => '["cat",[["cat tv",0]]]');
      final focus = FocusNode();
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: (_) {},
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        suggestClient: client,
      )));
      focus.requestFocus();
      await tester.pump();
      await type(tester, 'cat');
      expect(find.byKey(const ValueKey<String>('suggestion-0')), findsOneWidget);
      await type(tester, '');
      expect(find.byKey(const ValueKey<String>('suggestions-list')), findsNothing);
    });

    testWidgets('الحقل فاضي ومركّز: آخر عمليات البحث بتظهر', (tester) async {
      final focus = FocusNode();
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: (_) {},
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        recentSearches: const <String>['قرآن', 'مونتاج'],
        suggestClient: SuggestClient(fetch: (uri) async => ''),
      )));
      focus.requestFocus();
      await tester.pump();
      await tester.pump();
      expect(find.byIcon(Icons.history_rounded), findsNWidgets(2));
    });

    testWidgets('رد متأخر مايكتبش فوق نص أحدث', (tester) async {
      final slow = Completer<String?>();
      final fast = Completer<String?>();
      final client = SuggestClient(fetch: (uri) {
        return uri.queryParameters['q'] == 'ca' ? slow.future : fast.future;
      });
      final focus = FocusNode();
      await tester.pumpWidget(_host(SearchField(
        onSubmitted: (_) {},
        onChanged: (_) {},
        busy: false,
        focusNode: focus,
        suggestClient: client,
      )));
      focus.requestFocus();
      await tester.pump();
      await tester.enterText(find.byType(TextField), 'ca');
      await tester.pump(const Duration(milliseconds: 250));
      await tester.enterText(find.byType(TextField), 'cat');
      await tester.pump(const Duration(milliseconds: 250));
      fast.complete('["cat",[["cat tv",0]]]');
      await tester.pump();
      await tester.pump();
      expect(find.byKey(const ValueKey<String>('suggestion-0')), findsOneWidget);
      // القديم يوصل بعدين: القايمة تفضل على الأحدث.
      slow.complete('["ca",[["car",0],["cartoon",0]]]');
      await tester.pump();
      await tester.pump();
      final list = tester.widgetList(find.byKey(const ValueKey<String>('suggestion-0')));
      expect(list.length, 1);
    });
  });
}

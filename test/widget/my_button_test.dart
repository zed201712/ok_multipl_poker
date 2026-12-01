import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';

final _theme = buildAppTheme(Palette());

Widget _host(Widget child) => MaterialApp(
      theme: _theme,
      home: Scaffold(
        backgroundColor: Palette().backgroundSettings,
        body: Center(child: child),
      ),
    );

/// The background color the button actually paints.
Color? _fill(WidgetTester tester, Finder button) => tester
    .widget<Material>(find.descendant(of: button, matching: find.byType(Material)).first)
    .color;

TextStyle _label(WidgetTester tester, String text) =>
    tester.widget<RichText>(find.descendant(of: find.text(text), matching: find.byType(RichText))).text.style!;

void main() {
  final scheme = _theme.colorScheme;

  group('主要按鈕 MyButton', () {
    testWidgets('primary 底、onPrimary 字、20 粗體', (tester) async {
      await tester.pumpWidget(_host(MyButton(onPressed: () {}, child: const Text('大老二'))));

      expect(_fill(tester, find.byType(MyButton)), scheme.primary);
      final style = _label(tester, '大老二');
      expect(style.color, scheme.onPrimary);
      expect(style.fontSize, 20);
      expect(style.fontWeight, FontWeight.w700);
    });

    testWidgets('點擊呼叫 onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(MyButton(onPressed: () => taps++, child: const Text('大老二'))));
      await tester.tap(find.byType(MyButton));
      expect(taps, 1);
    });

    testWidgets('onPressed 為 null 時是停用樣式', (tester) async {
      await tester.pumpWidget(_host(const MyButton(onPressed: null, child: Text('開始'))));
      expect(_fill(tester, find.byType(MyButton)), isNot(scheme.primary));
    });
  });

  group('次要按鈕 MyButton.secondary', () {
    testWidgets('primaryContainer 底、onPrimaryContainer 字、20 粗體', (tester) async {
      await tester.pumpWidget(_host(MyButton.secondary(onPressed: () {}, child: const Text('關閉'))));

      expect(_fill(tester, find.byType(MyButton)), scheme.primaryContainer);
      final style = _label(tester, '關閉');
      expect(style.color, scheme.onPrimaryContainer);
      expect(style.fontSize, 20);
      expect(style.fontWeight, FontWeight.w700);
    });

    testWidgets('點擊呼叫 onPressed', (tester) async {
      var taps = 0;
      await tester.pumpWidget(_host(MyButton.secondary(onPressed: () => taps++, child: const Text('關閉'))));
      await tester.tap(find.byType(MyButton));
      expect(taps, 1);
    });
  });

  testWidgets('無障礙：對比度、點擊範圍、語意標籤', (tester) async {
    final handle = tester.ensureSemantics();
    await tester.pumpWidget(_host(Column(mainAxisSize: MainAxisSize.min, children: [
      MyButton(onPressed: () {}, child: const Text('大老二')),
      const SizedBox(height: 8),
      MyButton.secondary(onPressed: () {}, child: const Text('關閉')),
    ])));

    await expectLater(tester, meetsGuideline(textContrastGuideline));
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    handle.dispose();
  });
}

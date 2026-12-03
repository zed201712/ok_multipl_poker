import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/style/design_system.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/widgets/game_table.dart';

import 'table_test_harness.dart';

/// 牌桌上的按鈕配色（docs/specs/design-system.md「牌桌」）。
void main() {
  Material buttonMaterial(WidgetTester tester, String label) => tester.widget<Material>(
      find.descendant(of: find.widgetWithText(MyButton, label), matching: find.byType(Material)).first);

  Future<void> pumpButtons(WidgetTester tester) => pumpTable(
        tester,
        GameTableTheme(
          child: Row(children: [
            MyButton(onPressed: () {}, child: const Text('on')),
            const MyButton(child: Text('off')),
          ]),
        ),
      );

  testWidgets('啟用的主要按鈕用 tablePrimary 底、tableOnPrimary 字', (tester) async {
    await pumpButtons(tester);
    final m = buttonMaterial(tester, 'on');
    expect(m.color, DesignSystem.tablePrimary);
    expect(m.textStyle!.color, DesignSystem.tableOnPrimary);
  });

  testWidgets('停用的按鈕用淺色（tableOnSurface）的停用樣式', (tester) async {
    await pumpButtons(tester);
    final m = buttonMaterial(tester, 'off');
    // 透明度以 8 位元存，比對到 0.01。
    expect(m.textStyle!.color!.withValues(alpha: 1), DesignSystem.tableOnSurface);
    expect(m.textStyle!.color!.a, closeTo(0.38, 0.01));
    expect(m.color!.withValues(alpha: 1), DesignSystem.tableOnSurface);
    expect(m.color!.a, closeTo(0.12, 0.01));
  });
}

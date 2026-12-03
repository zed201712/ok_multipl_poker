import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/play_session/turn_label.dart';
import 'package:ok_multipl_poker/style/design_system.dart';

import 'table_test_harness.dart';

/// 自己的輪次標籤（docs/specs/big-two-board.md、poker-99-board.md「自己列」）。
void main() {
  Color pillColor(WidgetTester tester) {
    final box = tester.widget<Container>(
        find.descendant(of: find.byType(TurnLabel), matching: find.byType(Container)).first);
    return (box.decoration! as BoxDecoration).color!;
  }

  Color textColor(WidgetTester tester) =>
      tester.widget<Text>(find.descendant(of: find.byType(TurnLabel), matching: find.byType(Text))).style!.color!;

  testWidgets('輪到自己：「輪到你」，目前玩家色底、配字色', (tester) async {
    await pumpTable(tester, const Center(child: TurnLabel(isMyTurn: true)));
    expect(find.text('your_turn'), findsOneWidget);
    expect(pillColor(tester), DesignSystem.currentTurn);
    expect(textColor(tester), DesignSystem.onCurrentTurn);
  });

  testWidgets('自己是下一位：「下個出牌」，下一位色底、配字色', (tester) async {
    await pumpTable(tester, const Center(child: TurnLabel(isMyTurn: false, isNextTurn: true)));
    expect(find.text('poker_99.next_turn'), findsOneWidget);
    expect(pillColor(tester), DesignSystem.tablePrimary);
    expect(textColor(tester), DesignSystem.tableOnPrimary);
  });

  testWidgets('都不是：標籤不可見，但仍佔位（高度和輪到時一樣）', (tester) async {
    await pumpTable(tester, const Center(child: TurnLabel(isMyTurn: true)));
    final shownHeight = tester.getSize(find.byType(TurnLabel)).height;

    await pumpTable(tester, const Center(child: TurnLabel(isMyTurn: false)));
    expect(pillColor(tester), Colors.transparent);
    expect(textColor(tester), Colors.transparent);
    expect(tester.getSize(find.byType(TurnLabel)).height, shownHeight);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/design_system.dart';
import 'package:ok_multipl_poker/widgets/game_table.dart';

import 'table_test_harness.dart';

/// 實心牌桌（docs/specs/design-system.md「牌桌」）。
void main() {
  testWidgets('牌桌是實心色，顏色取自 theme 的 GameTableColors', (tester) async {
    await pumpTable(tester, const GameTable(child: SizedBox(width: 100, height: 100)));
    final box = tester.widget<DecoratedBox>(
        find.descendant(of: find.byType(GameTable), matching: find.byType(DecoratedBox)).first);
    final decoration = box.decoration as BoxDecoration;
    final context = tester.element(find.byType(GameTable));
    expect(decoration.color, Theme.of(context).extension<GameTableColors>()!.table);
    expect(decoration.color, DesignSystem.table);
    expect(decoration.image, isNull, reason: '牌桌不放圖片紋理');
  });
}

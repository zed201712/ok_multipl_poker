import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/play_session/game_result_panel.dart';
import 'package:ok_multipl_poker/play_session/sevens_table_grid.dart';
import 'package:ok_multipl_poker/style/my_button.dart';

import 'table_test_harness.dart';

/// 三款遊戲共用的結算面板，見 docs/specs/result-panel.md。
void main() {
  late int restarts;
  late int leaves;

  Future<void> pumpPanel(WidgetTester tester, List<ResultRow> rows, {String myId = 'carol'}) {
    restarts = 0;
    leaves = 0;
    return pumpTable(
      tester,
      Center(
        child: GameResultPanel(
          rows: rows,
          myId: myId,
          restartRequested: 1,
          restartTotal: 3,
          onRestart: () => restarts++,
          onLeave: () => leaves++,
        ),
      ),
    );
  }

  final rows = [
    ResultRow(uid: 'alice', name: 'Alice', rank: 1, number: '0'),
    ResultRow(uid: 'bob', name: 'Bob', rank: 2, cards: const ['C13', 'H1'], number: '2'),
    ResultRow(uid: 'carol', name: 'Carol', rank: 2, cards: const ['D2'], number: '1'),
  ];

  double rowY(WidgetTester tester, String uid) => tester.getTopLeft(find.byKey(GameResultPanel.rowKey(uid))).dy;
  Finder inRow(String uid, Finder matching) => find.descendant(of: find.byKey(GameResultPanel.rowKey(uid)), matching: matching);

  testWidgets('依名次每人一列，同名次自己在前；名次 1 標「贏」', (tester) async {
    await pumpPanel(tester, rows);
    expect(rowY(tester, 'alice'), lessThan(rowY(tester, 'carol')));
    expect(rowY(tester, 'carol'), lessThan(rowY(tester, 'bob')), reason: '同是第 2 名，自己在前');
    expect(inRow('alice', find.text('game.win')), findsOneWidget);
    expect(find.text('game.win'), findsOneWidget);
  });

  testWidgets('每列顯示翻開的牌與數字', (tester) async {
    await pumpPanel(tester, rows);
    expect(inRow('bob', find.byKey(SevensTableGrid.cardKey('C13'))), findsOneWidget);
    expect(inRow('bob', find.byKey(SevensTableGrid.cardKey('H1'))), findsOneWidget);
    expect(inRow('bob', find.text('2')), findsOneWidget);
    expect(inRow('carol', find.text('1')), findsOneWidget);
  });

  testWidgets('沒有人離開：重新開始可按，顯示已請求人數 / 真人數；按鈕送出重開與離開', (tester) async {
    await pumpPanel(tester, rows);
    expect(find.textContaining('1/3'), findsOneWidget);
    expect(find.text('game.left'), findsNothing);
    await tester.tap(find.widgetWithText(MyButton, 'game.restart'));
    await tester.tap(find.widgetWithText(MyButton, 'leave'));
    expect((restarts, leaves), (1, 1));
  });

  testWidgets('有人離開：他那列標「已離開」，重新開始失效但文字不變，離開仍可按', (tester) async {
    await pumpPanel(tester, [
      rows[0],
      ResultRow(uid: 'bob', name: 'Bob', rank: 2, number: '2', left: true),
      rows[2],
    ]);
    expect(inRow('bob', find.text('game.left')), findsOneWidget);
    expect(find.text('game.left'), findsOneWidget);
    final restart = tester.widget<MyButton>(find.widgetWithText(MyButton, 'game.restart'));
    expect(restart.onPressed, isNull);
    await tester.tap(find.widgetWithText(MyButton, 'leave'));
    expect(leaves, 1);
  });
}

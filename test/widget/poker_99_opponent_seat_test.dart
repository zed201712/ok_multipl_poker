import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/poker_99_state.dart';
import 'package:ok_multipl_poker/entities/poker_player.dart';
import 'package:ok_multipl_poker/play_session/poker_99_board_widget.dart';
import 'package:ok_multipl_poker/style/design_system.dart';

import 'table_test_harness.dart';

/// Poker 99 對手列的座位（docs/specs/poker-99-board.md「對局中佈局」對手列）。
void main() {
  final players = [
    for (final id in ['a', 'b', 'c']) PokerPlayer(uid: id, name: 'P$id', cards: ['S3']),
  ];
  final state = Poker99State(participants: players, seats: ['a', 'b', 'c'], currentPlayerId: 'a');

  Future<void> pumpSeat(WidgetTester tester, PokerPlayer player) =>
      pumpTable(tester, Center(child: Poker99OpponentSeat(poker99State: state, player: player)));

  Color nameColor(WidgetTester tester, PokerPlayer player) =>
      tester.widget<Text>(find.text(player.name)).style!.color!;

  testWidgets('座位是實心牌桌色', (tester) async {
    await pumpSeat(tester, players[2]);
    final box = tester.widget<Container>(
        find.descendant(of: find.byType(Poker99OpponentSeat), matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).color, DesignSystem.table);
  });

  testWidgets('名稱顏色：目前出牌者、下一位、其他', (tester) async {
    await pumpSeat(tester, players[0]);
    expect(nameColor(tester, players[0]), DesignSystem.currentTurn);
    await pumpSeat(tester, players[1]);
    expect(nameColor(tester, players[1]), DesignSystem.tablePrimary);
    await pumpSeat(tester, players[2]);
    expect(nameColor(tester, players[2]), DesignSystem.onTable);
  });
}

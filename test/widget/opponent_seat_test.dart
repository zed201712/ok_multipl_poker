import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/big_two_player.dart';
import 'package:ok_multipl_poker/play_session/opponent_seat.dart';
import 'package:ok_multipl_poker/style/design_system.dart';

import 'table_test_harness.dart';

/// 對手座位（docs/specs/big-two-board.md「對手座位」）。
void main() {
  final bot = BigTwoPlayer(uid: 'b1', name: 'Bot1', cards: List.filled(8, 'S3'));

  Future<void> pumpSeat(WidgetTester tester,
          {required bool isCurrentTurn, bool hasPassed = false, Axis direction = Axis.vertical}) =>
      pumpTable(tester, Center(
        child: OpponentSeat(
            player: bot.copyWith(hasPassed: hasPassed), isCurrentTurn: isCurrentTurn, direction: direction),
      ));

  testWidgets('顯示名稱與剩餘張數', (tester) async {
    await pumpSeat(tester, isCurrentTurn: false);
    expect(find.text('Bot1'), findsOneWidget);
    expect(find.text('8'), findsOneWidget);
  });

  testWidgets('輪到他：頭像外框＋「出牌中」文字，不只靠顏色', (tester) async {
    await pumpSeat(tester, isCurrentTurn: true);
    expect(find.text('game.playing_now'), findsOneWidget);
    expect(find.byKey(OpponentSeat.turnRingKey), findsOneWidget);
  });

  testWidgets('沒輪到他：沒有外框與「出牌中」', (tester) async {
    await pumpSeat(tester, isCurrentTurn: false);
    expect(find.text('game.playing_now'), findsNothing);
    expect(find.byKey(OpponentSeat.turnRingKey), findsNothing);
  });

  testWidgets('已 pass 又輪到他：外框與「出牌中」照常顯示', (tester) async {
    await pumpSeat(tester, isCurrentTurn: true, hasPassed: true);
    expect(find.text('game.playing_now'), findsOneWidget);
    expect(find.byKey(OpponentSeat.turnRingKey), findsOneWidget);
  });

  testWidgets('上方座位（橫向）：文字在頭像右邊，輪到時一樣有外框與「出牌中」', (tester) async {
    await pumpSeat(tester, isCurrentTurn: true, direction: Axis.horizontal);
    expect(find.byKey(OpponentSeat.turnRingKey), findsOneWidget);
    expect(find.text('game.playing_now'), findsOneWidget);
    expect(tester.getCenter(find.text('Bot1')).dx,
        greaterThan(tester.getRect(find.byKey(OpponentSeat.turnRingKey)).right));
  });

  Color seatColor(WidgetTester tester) {
    final box = tester.widget<Container>(
        find.descendant(of: find.byType(OpponentSeat), matching: find.byType(Container)).first);
    return (box.decoration! as BoxDecoration).color!;
  }

  Color nameColor(WidgetTester tester) => tester.widget<Text>(find.text('Bot1')).style!.color!;

  testWidgets('座位是實心牌桌色，已 pass 也一樣', (tester) async {
    await pumpSeat(tester, isCurrentTurn: false);
    expect(seatColor(tester), DesignSystem.table);
    await pumpSeat(tester, isCurrentTurn: false, hasPassed: true);
    expect(seatColor(tester), DesignSystem.table);
  });

  testWidgets('已 pass：顯示「跳過」，名稱維持牌桌上的字色', (tester) async {
    await pumpSeat(tester, isCurrentTurn: false, hasPassed: true);
    expect(find.text('pass'), findsOneWidget);
    expect(nameColor(tester), DesignSystem.onTable);
  });

  testWidgets('沒 pass：不顯示「跳過」', (tester) async {
    await pumpSeat(tester, isCurrentTurn: false);
    expect(find.text('pass'), findsNothing);
  });

  testWidgets('已 pass 又輪到他：只顯示「出牌中」，名稱是目前玩家色', (tester) async {
    await pumpSeat(tester, isCurrentTurn: true, hasPassed: true);
    expect(find.text('pass'), findsNothing);
    expect(nameColor(tester), DesignSystem.currentTurn);
  });
}


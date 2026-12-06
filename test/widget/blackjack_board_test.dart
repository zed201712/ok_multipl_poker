import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/play_session/blackjack_board_widget.dart';
import 'package:ok_multipl_poker/play_session/blackjack_play_area.dart';
import 'package:ok_multipl_poker/play_session/opponent_seat.dart';

import 'table_test_harness.dart';

/// 21 點對局畫面（docs/specs/blackjack-board.md）。
/// 翻譯在測試裡不載入，`tr()` 回傳 key 本身。
void main() {
  /// 我（me）和一位對手 p2，第 2 回合。
  BlackjackState stateWith({required List<String> hand, bool meStood = false, String myDecision = ''}) {
    return BlackjackState(
      participants: [
        BlackjackPlayer(uid: 'me', name: 'Me', cards: hand, stood: meStood, decision: myDecision),
        BlackjackPlayer(uid: 'p2', name: 'P2', cards: const ['C2', 'C3']),
      ],
      seats: const ['me', 'p2'],
      deck: const ['D2'],
      round: 2,
    );
  }

  group('牌桌內容（BlackjackPlayArea）', () {
    var hits = 0;
    var stands = 0;
    var sendSucceeds = true;

    Future<void> pumpArea(WidgetTester tester, BlackjackState state, {bool reset = true}) {
      if (reset) {
        hits = 0;
        stands = 0;
        sendSucceeds = true;
      }
      return pumpTable(
        tester,
        Center(
          child: SizedBox(
            width: 688,
            height: 344,
            child: BlackjackPlayArea(
              state: state,
              myId: 'me',
              onHit: () async {
                hits++;
                return sendSucceeds;
              },
              onStand: () async {
                stands++;
                return sendSucceeds;
              },
            ),
          ),
        ),
      );
    }

    testWidgets('要決定時：有要牌與停牌，按了送出；提示「要牌還是停牌？」', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      expect(find.text('blackjack.hint_decide'), findsOneWidget);
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      expect((hits, stands), (1, 0));
    });

    testWidgets('按停牌送出停牌', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      await tester.tap(find.byKey(BlackjackPlayArea.standKey));
      expect((hits, stands), (0, 1));
    });

    testWidgets('按下後鎖住：連按要牌、再按停牌，只送出一次', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      await tester.tap(find.byKey(BlackjackPlayArea.standKey));
      await tester.pump();
      expect((hits, stands), (1, 0));
    });

    testWidgets('自己的狀態變了就解鎖：拿到新牌後可以再要牌', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S2', 'S3']));
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      await pumpArea(tester, stateWith(hand: ['S2', 'S3']), reset: false); // 別人的更新：自己的狀態沒變
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      expect(hits, 1);
      await pumpArea(tester, stateWith(hand: ['S2', 'S3', 'S4']), reset: false);
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      expect(hits, 2);
    });

    testWidgets('送出失敗就解鎖：可以再按一次', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      sendSucceeds = false;
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      await tester.pump();
      await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
      expect(hits, 2);
    });

    testWidgets('這一步已決定：沒有按鈕，提示「等其他玩家」；手牌位置不跳動', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      final decidingAt = tester.getTopLeft(find.byKey(BlackjackPlayArea.cardKey('S10')));

      await pumpArea(tester, stateWith(hand: ['S10', 'S6'], myDecision: 'hit'));
      expect(find.byKey(BlackjackPlayArea.hitKey), findsNothing);
      expect(find.byKey(BlackjackPlayArea.standKey), findsNothing);
      expect(find.text('blackjack.hint_waiting'), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(BlackjackPlayArea.cardKey('S10'))), decidingAt);
    });

    testWidgets('這回合已停：沒有按鈕，提示「等其他玩家」', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S8'], meStood: true));
      expect(find.byKey(BlackjackPlayArea.hitKey), findsNothing);
      expect(find.text('blackjack.hint_waiting'), findsOneWidget);
    });

    testWidgets('牌桌上方顯示回合數', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      expect(find.byKey(BlackjackPlayArea.roundKey), findsOneWidget);
    });

    testWidgets('我的點數：軟牌寫成「小 / 大」', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S1', 'S6']));
      expect(tester.widget<Text>(find.byKey(BlackjackPlayArea.myPointsKey)).data, '7 / 17');
    });

    testWidgets('我的點數：硬牌只寫一個數字', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
      expect(tester.widget<Text>(find.byKey(BlackjackPlayArea.myPointsKey)).data, '16');
    });
  });

  group('回合結果（BlackjackRoundResult）', () {
    BlackjackState afterRound(List<RoundEntry> lastRound) => stateWith(hand: ['S2', 'S3']).copyWith(lastRound: lastRound);

    Finder inRow(String uid, Finder matching) =>
        find.descendant(of: find.byKey(BlackjackRoundResult.rowKey(uid)), matching: matching);

    testWidgets('每人一列：那回合的牌與點數，得分的人標 +1', (tester) async {
      await pumpTable(
        tester,
        Center(
          child: BlackjackRoundResult(
            state: afterRound([
              RoundEntry(uid: 'me', cards: const ['S10', 'S9'], scored: true),
              RoundEntry(uid: 'p2', cards: const ['C10', 'C8'], scored: false),
            ]),
          ),
        ),
      );
      expect(inRow('me', find.text('19')), findsOneWidget);
      expect(inRow('me', find.text('+1')), findsOneWidget);
      expect(inRow('p2', find.text('18')), findsOneWidget);
      expect(inRow('p2', find.text('+1')), findsNothing);
      expect(find.text('blackjack.no_one_scored'), findsNothing);
    });

    testWidgets('所有人都爆牌：寫「沒有人得分」', (tester) async {
      await pumpTable(
        tester,
        Center(
          child: BlackjackRoundResult(
            state: afterRound([
              RoundEntry(uid: 'me', cards: const ['S10', 'S9', 'S5'], scored: false),
              RoundEntry(uid: 'p2', cards: const ['C10', 'C8', 'C7'], scored: false),
            ]),
          ),
        ),
      );
      expect(find.text('blackjack.no_one_scored'), findsOneWidget);
      expect(find.text('+1'), findsNothing);
    });
  });

  group('對手座位的位置', () {
    test('依對手人數，第 1 位（我的下一位）→ 最後一位', () {
      expect(blackjackSeatSlots(1), [SeatSlot.topCenter]);
      expect(blackjackSeatSlots(2), [SeatSlot.topCenter, SeatSlot.left]);
      expect(blackjackSeatSlots(3), [SeatSlot.right, SeatSlot.topCenter, SeatSlot.left]);
      expect(blackjackSeatSlots(4), [SeatSlot.right, SeatSlot.topRight, SeatSlot.topLeft, SeatSlot.left]);
      expect(blackjackSeatSlots(5), [SeatSlot.right, SeatSlot.topRight, SeatSlot.topCenter, SeatSlot.topLeft, SeatSlot.left]);
    });
  });

  group('對手座位（OpponentSeat.blackjack）', () {
    Future<void> pumpSeat(WidgetTester tester, BlackjackPlayer player) =>
        pumpTable(tester, Center(child: OpponentSeat.blackjack(player: player)));

    BlackjackPlayer p2({List<String> cards = const ['C10', 'C7'], bool stood = false, String decision = ''}) =>
        BlackjackPlayer(uid: 'p2', name: 'P2', cards: cards, stood: stood, decision: decision, score: 3);

    testWidgets('顯示張數、點數與總分', (tester) async {
      await pumpSeat(tester, p2());
      expect(find.text('2'), findsOneWidget);
      expect(find.text('17'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
    });

    testWidgets('還沒決定：「考慮中」並加外框', (tester) async {
      await pumpSeat(tester, p2());
      expect(find.text('blackjack.status_thinking'), findsOneWidget);
      expect(find.byKey(OpponentSeat.turnRingKey), findsOneWidget);
    });

    testWidgets('已決定：「已決定」，不加外框，看不到決定了什麼', (tester) async {
      await pumpSeat(tester, p2(decision: 'hit'));
      expect(find.text('blackjack.status_decided'), findsOneWidget);
      expect(find.byKey(OpponentSeat.turnRingKey), findsNothing);
      expect(find.textContaining('hit'), findsNothing);
    });

    testWidgets('這回合已停：依手牌顯示停牌／爆牌／21', (tester) async {
      await pumpSeat(tester, p2(stood: true));
      expect(find.text('blackjack.status_stand'), findsOneWidget);

      await pumpSeat(tester, p2(cards: const ['C10', 'C7', 'C9'], stood: true));
      expect(find.text('blackjack.status_bust'), findsOneWidget);

      await pumpSeat(tester, p2(cards: const ['C1', 'C13'], stood: true));
      expect(find.text('blackjack.status_21'), findsOneWidget);
    });
  });
}

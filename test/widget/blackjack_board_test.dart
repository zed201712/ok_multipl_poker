import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/play_session/blackjack_board_widget.dart';
import 'package:ok_multipl_poker/play_session/blackjack_play_area.dart';
import 'package:ok_multipl_poker/play_session/opponent_seat.dart';
import 'package:ok_multipl_poker/play_session/sevens_table_grid.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/widgets/game_table.dart';
import 'package:ok_multipl_poker/widgets/player_avatar_widget.dart';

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
            // 和正式畫面一樣放在牌桌上，對比度才量得到牌桌底色。
            child: GameTable(child: BlackjackPlayArea(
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
            )),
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

    testWidgets('這回合已停：沒有按鈕，提示依手牌寫你停牌了／你爆牌了／21！', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S10', 'S8'], meStood: true));
      expect(find.byKey(BlackjackPlayArea.hitKey), findsNothing);
      expect(find.text('blackjack.hint_you_stand'), findsOneWidget);
      expect(find.text('blackjack.hint_waiting'), findsNothing);

      await pumpArea(tester, stateWith(hand: ['S10', 'S8', 'S5'], meStood: true));
      expect(find.text('blackjack.hint_you_bust'), findsOneWidget);

      await pumpArea(tester, stateWith(hand: ['S1', 'S13'], meStood: true));
      expect(find.text('blackjack.hint_you_21'), findsOneWidget);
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

    group('上回合', () {
      final lastRound = [
        RoundEntry(uid: 'me', cards: const ['S10', 'S9'], scored: true),
        RoundEntry(uid: 'p2', cards: const ['C10', 'C8'], scored: false),
      ];
      BlackjackState withLastRound({int round = 2}) =>
          stateWith(hand: ['S10', 'S6']).copyWith(lastRound: lastRound, round: round);

      testWidgets('第 1 回合還沒結束：沒有上回合按鈕，也沒有結果', (tester) async {
        await pumpArea(tester, stateWith(hand: ['S10', 'S6']));
        expect(find.byKey(BlackjackPlayArea.lastRoundKey), findsNothing);
        expect(find.byType(BlackjackRoundResult), findsNothing);
      });

      testWidgets('有上回合：結果打開，同時還能要牌', (tester) async {
        await pumpArea(tester, withLastRound());
        expect(find.byType(BlackjackRoundResult), findsOneWidget);
        await tester.tap(find.byKey(BlackjackPlayArea.hitKey));
        expect(hits, 1);
      });

      testWidgets('按上回合關掉，再按一次打開', (tester) async {
        await pumpArea(tester, withLastRound());
        await tester.tap(find.byKey(BlackjackPlayArea.lastRoundKey));
        await tester.pump();
        expect(find.byType(BlackjackRoundResult), findsNothing);
        await tester.tap(find.byKey(BlackjackPlayArea.lastRoundKey));
        await tester.pump();
        expect(find.byType(BlackjackRoundResult), findsOneWidget);
      });

      testWidgets('關掉後同一回合的更新不打開；換回合自動打開', (tester) async {
        await pumpArea(tester, withLastRound(round: 2));
        await tester.tap(find.byKey(BlackjackPlayArea.lastRoundKey));
        await tester.pump();
        await pumpArea(tester, withLastRound(round: 2), reset: false);
        expect(find.byType(BlackjackRoundResult), findsNothing);
        await pumpArea(tester, withLastRound(round: 3), reset: false);
        expect(find.byType(BlackjackRoundResult), findsOneWidget);
      });

      testWidgets('6 人、結果打開、手上 5 張牌：版面放得下', (tester) async {
        final uids = ['me', 'p2', 'p3', 'p4', 'p5', 'p6'];
        final state = BlackjackState(
          participants: [
            BlackjackPlayer(uid: 'me', name: 'Me', cards: const ['S2', 'S3', 'S4', 'S5', 'S6']),
            for (final uid in uids.skip(1)) BlackjackPlayer(uid: uid, name: 'Player $uid', cards: const ['C2', 'C3']),
          ],
          seats: uids,
          deck: const ['D2'],
          round: 2,
          lastRound: [for (final uid in uids) RoundEntry(uid: uid, cards: const ['H10', 'H9', 'H5'], scored: false)],
        );
        await pumpArea(tester, state);
        expect(find.byType(BlackjackRoundResult), findsOneWidget);
        expect(tester.takeException(), isNull);
      });

      testWidgets('文字對比度與上回合按鈕的點擊範圍', (tester) async {
        await pumpArea(tester, withLastRound());
        await expectLater(tester, meetsGuideline(textContrastGuideline));
        final button = tester.getSize(find.byKey(BlackjackPlayArea.lastRoundKey));
        expect(button.width, greaterThanOrEqualTo(48));
        expect(button.height, greaterThanOrEqualTo(48));
      });
    });
  });

  group('回合結果（BlackjackRoundResult）', () {
    BlackjackState afterRound(List<RoundEntry> lastRound) => stateWith(hand: ['S2', 'S3']).copyWith(lastRound: lastRound);

    Finder inRow(String uid, Finder matching) =>
        find.descendant(of: find.byKey(BlackjackRoundResult.rowKey(uid)), matching: matching);

    testWidgets('每人一格：點數，得分的人標 +1；不放牌', (tester) async {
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
      expect(find.byType(SevensCardFace), findsNothing);
    });

    testWidgets('爆牌寫「爆 N」', (tester) async {
      await pumpTable(
        tester,
        Center(
          child: BlackjackRoundResult(
            state: afterRound([
              RoundEntry(uid: 'me', cards: const ['S10', 'S9'], scored: true),
              RoundEntry(uid: 'p2', cards: const ['C10', 'C8', 'C7'], scored: false),
            ]),
          ),
        ),
      );
      expect(inRow('p2', find.text('blackjack.bust_points')), findsOneWidget);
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

    Color badgeColor(WidgetTester tester) =>
        ((tester.widget<Container>(find.byKey(OpponentSeat.badgeKey)).decoration as BoxDecoration).color)!;

    double avatarOpacity(WidgetTester tester) {
      final opacity = find.ancestor(of: find.byType(PlayerAvatarWidget), matching: find.byType(Opacity));
      return opacity.evaluate().isEmpty ? 1 : tester.widget<Opacity>(opacity.first).opacity;
    }

    testWidgets('還沒停：沒有徽章', (tester) async {
      await pumpSeat(tester, p2(decision: 'hit'));
      expect(find.byKey(OpponentSeat.badgeKey), findsNothing);
    });

    testWidgets('停牌：「停牌 N」徽章，onTable 底；頭像不淡化', (tester) async {
      await pumpSeat(tester, p2(stood: true));
      expect(find.text('blackjack.status_stand_points'), findsOneWidget);
      final colors = Theme.of(tester.element(find.byType(OpponentSeat))).extension<GameTableColors>()!;
      expect(badgeColor(tester), colors.onTable);
      expect(avatarOpacity(tester), 1);
    });

    testWidgets('爆牌：「爆牌 N」徽章，牌桌配色的 error 底；頭像淡化成 40%', (tester) async {
      await pumpSeat(tester, p2(cards: const ['C10', 'C7', 'C9'], stood: true));
      expect(find.text('blackjack.status_bust_points'), findsOneWidget);
      final theme = Theme.of(tester.element(find.byType(OpponentSeat)));
      expect(badgeColor(tester), buildTableTheme(theme).colorScheme.error);
      expect(avatarOpacity(tester), 0.4);
    });

    testWidgets('21：「21」徽章，currentTurn 底', (tester) async {
      await pumpSeat(tester, p2(cards: const ['C1', 'C13'], stood: true));
      expect(find.text('blackjack.status_21'), findsOneWidget);
      final colors = Theme.of(tester.element(find.byType(OpponentSeat))).extension<GameTableColors>()!;
      expect(badgeColor(tester), colors.currentTurn);
    });

    testWidgets('徽章出現時從放大縮回原大小，0.3 秒', (tester) async {
      await pumpSeat(tester, p2(decision: 'stand'));
      await pumpSeat(tester, p2(stood: true));
      double scale() => tester
          .widget<Transform>(find.ancestor(of: find.byKey(OpponentSeat.badgeKey), matching: find.byType(Transform)).first)
          .transform
          .getMaxScaleOnAxis();
      expect(scale(), greaterThan(1));
      await tester.pump(const Duration(milliseconds: 300));
      expect(scale(), 1);
    });

    testWidgets('徽章的文字對比度', (tester) async {
      for (final player in [
        p2(stood: true),
        p2(cards: const ['C10', 'C7', 'C9'], stood: true),
        p2(cards: const ['C1', 'C13'], stood: true),
      ]) {
        await pumpSeat(tester, player);
        await tester.pump(const Duration(milliseconds: 300));
        await expectLater(tester, meetsGuideline(textContrastGuideline));
      }
    });
  });
}

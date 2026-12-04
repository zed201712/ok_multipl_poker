import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/play_session/opponent_seat.dart';
import 'package:ok_multipl_poker/play_session/sevens_play_area.dart';
import 'package:ok_multipl_poker/play_session/sevens_result_panel.dart';
import 'package:ok_multipl_poker/play_session/sevens_table_grid.dart';
import 'package:ok_multipl_poker/style/my_button.dart';

import 'table_test_harness.dart';

/// 接龍對局畫面（docs/specs/sevens-board.md）；對應分鏡 explain/images/接龍/接龍-測試.png 的 T9–T12。
/// 翻譯在測試裡不載入，`tr()` 回傳 key 本身。
void main() {
  /// 我（me）和三位對手；[hand] 是我的手牌。
  SevensState stateWith({
    required List<String> hand,
    List<String> table = const [],
    String current = 'me',
    String lastPlayed = '',
  }) {
    return SevensState(
      participants: [
        SevensPlayer(uid: 'me', name: 'Me', cards: hand),
        SevensPlayer(uid: 'p2', name: 'P2', cards: const ['C1']),
        SevensPlayer(uid: 'p3', name: 'P3', cards: const ['C2']),
        SevensPlayer(uid: 'p4', name: 'P4', cards: const ['C3']),
      ],
      seats: const ['me', 'p2', 'p3', 'p4'],
      currentPlayerId: current,
      starterId: 'me',
      tableCards: table,
      lastPlayedCard: lastPlayed,
    );
  }

  group('自己的手牌與出牌（T9）', () {
    late List<String> played;

    Future<void> pumpArea(WidgetTester tester, SevensState state) {
      played = [];
      return pumpTable(
        tester,
        Center(
          child: SizedBox(
            width: 688,
            height: 344,
            child: SevensPlayArea(state: state, myId: 'me', onPlay: played.add, onCover: (_) {}),
          ),
        ),
      );
    }

    Finder handCard(String card) => find.byKey(SevensPlayArea.handCardKey(card));

    /// The target frame sits one rank to the right of [card], in the same row.
    void expectTargetAfter(WidgetTester tester, String card, {required String reason}) {
      final target = tester.getRect(find.byKey(SevensTableGrid.targetKey));
      final left = tester.getRect(find.byKey(SevensTableGrid.cardKey(card)));
      expect(target.top, closeTo(left.top, 0.01), reason: reason);
      expect(target.left, greaterThan(left.left), reason: reason);
      expect(target.left, lessThan(left.right), reason: '$reason（左右重疊）');
    }

    bool isDimmed(WidgetTester tester, String card) {
      expect(
        tester.widgetList<Opacity>(find.ancestor(of: handCard(card), matching: find.byType(Opacity))).where((o) => o.opacity < 1),
        isEmpty,
        reason: '手牌維持不透明',
      );
      return find.byKey(SevensPlayArea.dimmedKey(card)).evaluate().isNotEmpty;
    }

    // 桌上 ♠7 ♠8：能出 ♠9、♥7；不能出 ♠J、♦2
    final state = stateWith(hand: ['S9', 'S11', 'H7', 'D2'], table: ['S7', 'S8'], lastPlayed: 'S8');

    testWidgets('輪到我：能出的亮、不能出的暗', (tester) async {
      await pumpArea(tester, state);
      expect(isDimmed(tester, 'S9'), isFalse);
      expect(isDimmed(tester, 'H7'), isFalse);
      expect(isDimmed(tester, 'S11'), isTrue);
      expect(isDimmed(tester, 'D2'), isTrue);
    });

    testWidgets('點能出的牌：抬起，桌上它要去的格子標出；再點同一張就出牌', (tester) async {
      await pumpArea(tester, state);
      final restingTop = tester.getTopLeft(handCard('S9')).dy;

      await tester.tap(handCard('S9'));
      await tester.pump();
      expect(tester.getTopLeft(handCard('S9')).dy, lessThan(restingTop), reason: '抬起');
      expectTargetAfter(tester, 'S8', reason: '♠9 要去的位置標出');
      expect(played, isEmpty, reason: '第一次點只是選');

      await tester.tap(handCard('S9'));
      await tester.pump();
      expect(played, ['S9']);
    });

    testWidgets('點另一張能出的牌改選那張', (tester) async {
      await pumpArea(tester, state);
      await tester.tap(handCard('S9'));
      await tester.pump();
      await tester.tap(handCard('H7'));
      await tester.pump();
      final target = tester.getRect(find.byKey(SevensTableGrid.targetKey));
      final s7 = tester.getRect(find.byKey(SevensTableGrid.cardKey('S7')));
      expect(target.left, closeTo(s7.left, 0.01), reason: '♥7 在 ♠7 正下方');
      expect(target.top, greaterThan(s7.top));
      expect(find.byKey(SevensTableGrid.targetKey), findsOneWidget, reason: '只標一個位置');
      expect(played, isEmpty);
    });

    testWidgets('點不能出的牌沒反應', (tester) async {
      await pumpArea(tester, state);
      final restingTop = tester.getTopLeft(handCard('S11')).dy;
      await tester.tap(handCard('S11'));
      await tester.pump();
      await tester.tap(handCard('S11'));
      await tester.pump();
      expect(tester.getTopLeft(handCard('S11')).dy, restingTop);
      expect(find.byKey(SevensTableGrid.targetKey), findsNothing);
      expect(played, isEmpty);
    });

    testWidgets('不是我的回合：手牌不變暗，點了沒反應', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S9', 'S11'], table: ['S7', 'S8'], current: 'p2'));
      expect(isDimmed(tester, 'S9'), isFalse);
      expect(isDimmed(tester, 'S11'), isFalse);
      await tester.tap(handCard('S9'));
      await tester.pump();
      await tester.tap(handCard('S9'));
      await tester.pump();
      expect(find.byKey(SevensTableGrid.targetKey), findsNothing);
      expect(played, isEmpty);
    });
  });

  group('沒有能出的牌：蓋牌（T10）', () {
    late List<String> covered;

    Future<void> pumpArea(WidgetTester tester, SevensState state) {
      covered = [];
      return pumpTable(
        tester,
        Center(
          child: SizedBox(
            width: 688,
            height: 344,
            child: SevensPlayArea(state: state, myId: 'me', onPlay: (_) {}, onCover: covered.add),
          ),
        ),
      );
    }

    Finder handCard(String card) => find.byKey(SevensPlayArea.handCardKey(card));
    Finder coverButton() => find.widgetWithText(MyButton, 'sevens.cover');
    bool coverEnabled(WidgetTester tester) => tester.widget<MyButton>(coverButton()).onPressed != null;

    // 桌上只有 ♠7，手上 ♣K、♦5 都不能出
    final stuck = stateWith(hand: ['C13', 'D5'], table: ['S7']);

    testWidgets('出現橫幅，手牌全部變暗，蓋牌鈕要先選牌才能按', (tester) async {
      await pumpArea(tester, stuck);
      expect(find.text('sevens.no_playable'), findsOneWidget);
      for (final card in ['C13', 'D5']) {
        expect(
          find.byKey(SevensPlayArea.dimmedKey(card)).evaluate().isNotEmpty,
          isTrue,
          reason: '$card 變暗',
        );
      }
      expect(coverEnabled(tester), isFalse);
    });

    testWidgets('選一張：抬起並顯示 +N 分；按蓋牌才送出', (tester) async {
      await pumpArea(tester, stuck);
      final restingTop = tester.getTopLeft(handCard('D5')).dy;

      await tester.tap(handCard('D5'));
      await tester.pump();
      expect(tester.getTopLeft(handCard('D5')).dy, lessThan(restingTop));
      expect(find.textContaining('+5'), findsOneWidget);
      expect(covered, isEmpty, reason: '點牌不會直接蓋');
      expect(coverEnabled(tester), isTrue);

      await tester.tap(handCard('C13'));
      await tester.pump();
      expect(find.textContaining('+13'), findsOneWidget, reason: '改選 ♣K');

      await tester.tap(coverButton());
      await tester.pump();
      expect(covered, ['C13']);
    });

    testWidgets('有能出的牌時沒有橫幅，蓋牌鈕不能按', (tester) async {
      await pumpArea(tester, stateWith(hand: ['S8', 'D5'], table: ['S7']));
      expect(find.text('sevens.no_playable'), findsNothing);
      await tester.tap(handCard('D5'));
      await tester.pump();
      expect(coverEnabled(tester), isFalse);
    });
  });

  group('桌面與對手（T11）', () {
    Future<void> pumpGrid(WidgetTester tester, List<String> table, {String lastPlayed = ''}) => pumpTable(
          tester,
          Center(
            child: SizedBox(
              width: 688,
              height: 200,
              child: SevensTableGrid(state: stateWith(hand: const [], table: table, lastPlayed: lastPlayed)),
            ),
          ),
        );

    Rect rectOf(WidgetTester tester, String card) => tester.getRect(find.byKey(SevensTableGrid.cardKey(card)));

    testWidgets('只畫桌上的牌，最後上桌的那張留框', (tester) async {
      await pumpGrid(tester, ['S7', 'S8', 'H7'], lastPlayed: 'H7');
      expect(find.byType(SevensCardFace), findsNWidgets(3), reason: '沒有牌的位置不畫');
      expect(
        find.ancestor(of: find.byKey(SevensTableGrid.cardKey('H7')), matching: find.byKey(SevensTableGrid.lastPlayedKey)),
        findsOneWidget,
      );
      expect(find.byKey(SevensTableGrid.lastPlayedKey), findsOneWidget);
    });

    testWidgets('牌高 = 可用高 ÷ 2.5，寬 = 高 × 0.72', (tester) async {
      await pumpGrid(tester, ['S7']);
      final size = rectOf(tester, 'S7').size;
      expect(size.height, closeTo(200 / 2.5, 0.01));
      expect(size.width, closeTo(200 / 2.5 * 0.72, 0.01));
    });

    testWidgets('位置：7 在正中間，A 在左、K 在右；♠♥♣♦ 由上到下；上下左右都重疊', (tester) async {
      await pumpGrid(tester, ['S1', 'S6', 'S7', 'S8', 'S13', 'H7', 'C7', 'D7']);
      final gridCenter = tester.getCenter(find.byType(SevensTableGrid)).dx;
      expect(rectOf(tester, 'S7').center.dx, closeTo(gridCenter, 0.01), reason: '7 在正中間');
      expect(rectOf(tester, 'S1').left, lessThan(rectOf(tester, 'S7').left));
      expect(rectOf(tester, 'S13').left, greaterThan(rectOf(tester, 'S7').left));
      final s7 = rectOf(tester, 'S7');
      expect(rectOf(tester, 'S8').left, closeTo(s7.left + s7.width * 0.6, 0.01), reason: '每差 1 點移 0.6 張寬');
      final rows = [for (final c in ['S7', 'H7', 'C7', 'D7']) rectOf(tester, c).top];
      expect(rows, orderedEquals(List.of(rows)..sort()), reason: '♠♥♣♦ 由上到下');
      expect(rectOf(tester, 'H7').top, closeTo(s7.top + s7.height / 2, 0.01), reason: '每列往下移半張高');
    });

    testWidgets('疊放：點數大的蓋在小的上面，下面的列蓋在上面的列上', (tester) async {
      await pumpGrid(tester, ['S8', 'S6', 'S7', 'H7']);
      final order = [
        for (final e in find.byType(SevensCardFace).evaluate()) (e.widget as SevensCardFace).card,
      ];
      expect(order.indexOf('S6'), lessThan(order.indexOf('S7')));
      expect(order.indexOf('S7'), lessThan(order.indexOf('S8')));
      expect(order.indexOf('S8'), lessThan(order.indexOf('H7')), reason: '♥ 列在 ♠ 列上面');
    });

    Future<void> pumpSeat(WidgetTester tester, SevensPlayer player, {required bool isCurrentTurn}) =>
        pumpTable(tester, Center(child: OpponentSeat.sevens(player: player, isCurrentTurn: isCurrentTurn)));

    final opponent = SevensPlayer(uid: 'p2', name: 'P2', cards: List.filled(9, 'C1'), coveredCards: const ['H1', 'D2']);

    testWidgets('對手座位顯示剩餘手牌數與蓋牌數', (tester) async {
      await pumpSeat(tester, opponent, isCurrentTurn: false);
      expect(find.text('9'), findsOneWidget);
      expect(find.text('2'), findsOneWidget);
    });

    testWidgets('對手上一個動作是蓋牌：座位顯示「蓋牌」', (tester) async {
      await pumpSeat(tester, opponent.copyWith(lastActionWasCover: true), isCurrentTurn: false);
      expect(find.text('sevens.covered'), findsOneWidget);
    });

    testWidgets('輪到他時只顯示「出牌中」', (tester) async {
      await pumpSeat(tester, opponent.copyWith(lastActionWasCover: true), isCurrentTurn: true);
      expect(find.text('game.playing_now'), findsOneWidget);
      expect(find.text('sevens.covered'), findsNothing);
    });

    testWidgets('上一個動作是出牌：不顯示「蓋牌」', (tester) async {
      await pumpSeat(tester, opponent, isCurrentTurn: false);
      expect(find.text('sevens.covered'), findsNothing);
    });
  });

  group('結算（T12）', () {
    // 分數：me 0、p2 13、p3 1、p4 5 → 名次 me、p3、p4、p2
    final finished = SevensState(
      participants: [
        SevensPlayer(uid: 'me', name: 'Me', cards: const []),
        SevensPlayer(uid: 'p2', name: 'P2', cards: const [], coveredCards: const ['C13']),
        SevensPlayer(uid: 'p3', name: 'P3', cards: const [], coveredCards: const ['H1']),
        SevensPlayer(uid: 'bot_1', name: 'Bot 1', cards: const [], coveredCards: const ['D2', 'S3'], isBot: true),
      ],
      seats: const ['me', 'p2', 'p3', 'bot_1'],
      currentPlayerId: 'me',
      starterId: 'me',
      winner: 'me',
      restartRequesters: const ['p2'],
    );

    late int restarts;
    late int leaves;

    Future<void> pumpPanel(WidgetTester tester) {
      restarts = 0;
      leaves = 0;
      return pumpTable(
        tester,
        Center(
          child: SevensResultPanel(
            state: finished,
            delegate: SevensDelegate(),
            onRestart: () => restarts++,
            onLeave: () => leaves++,
          ),
        ),
      );
    }

    testWidgets('依名次每人一列，顯示分數，第一名標「贏」', (tester) async {
      await pumpPanel(tester);
      final rows = ['me', 'p3', 'bot_1', 'p2'].map((uid) => tester.getTopLeft(find.byKey(SevensResultPanel.rowKey(uid))).dy).toList();
      expect(rows, orderedEquals(List.of(rows)..sort()), reason: '名次由上到下');
      for (final (uid, score) in [('me', 0), ('p3', 1), ('bot_1', 5), ('p2', 13)]) {
        expect(find.descendant(of: find.byKey(SevensResultPanel.rowKey(uid)), matching: find.text('$score')), findsOneWidget,
            reason: '$uid $score 分');
      }
      expect(find.descendant(of: find.byKey(SevensResultPanel.rowKey('me')), matching: find.text('sevens.win')), findsOneWidget);
      expect(find.text('sevens.win'), findsOneWidget);
    });

    testWidgets('翻開所有人的蓋牌', (tester) async {
      await pumpPanel(tester);
      for (final (uid, card) in [('p2', 'C13'), ('p3', 'H1'), ('bot_1', 'D2'), ('bot_1', 'S3')]) {
        expect(
          find.descendant(of: find.byKey(SevensResultPanel.rowKey(uid)), matching: find.byKey(SevensTableGrid.cardKey(card))),
          findsOneWidget,
          reason: '$uid 的 $card',
        );
      }
    });

    testWidgets('再來一局顯示已請求人數 / 真人數；按鈕送出重開與離開', (tester) async {
      await pumpPanel(tester);
      expect(find.textContaining('1/3'), findsOneWidget, reason: '3 位真人裡 1 位已請求');
      await tester.tap(find.widgetWithText(MyButton, 'game.restart'));
      await tester.tap(find.widgetWithText(MyButton, 'leave'));
      expect((restarts, leaves), (1, 1));
    });
  });
}

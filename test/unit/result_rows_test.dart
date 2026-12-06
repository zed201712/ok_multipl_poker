import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/entities/big_two_player.dart';
import 'package:ok_multipl_poker/entities/big_two_state.dart';
import 'package:ok_multipl_poker/entities/poker_99_state.dart';
import 'package:ok_multipl_poker/entities/poker_player.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/play_session/big_two_board_widget.dart';
import 'package:ok_multipl_poker/play_session/blackjack_board_widget.dart';
import 'package:ok_multipl_poker/play_session/game_result_panel.dart';
import 'package:ok_multipl_poker/play_session/poker_99_board_widget.dart';
import 'package:ok_multipl_poker/play_session/sevens_board_widget.dart';

/// 結算列與排序，見 docs/specs/result-panel.md 與各遊戲 board spec 的「結算」。
void main() {
  List<String> uids(List<ResultRow> rows) => rows.map((r) => r.uid).toList();

  group('orderForViewer：名次小的在前，同名次自己在前，其餘照原順序', () {
    final rows = [
      ResultRow(uid: 'alice', name: 'Alice', rank: 1),
      ResultRow(uid: 'bob', name: 'Bob', rank: 2),
      ResultRow(uid: 'carol', name: 'Carol', rank: 2),
    ];

    test('大老二 3 人 Alice 贏：兩個輸家都看到自己在第 2 列', () {
      expect(uids(orderForViewer(rows, 'bob')), ['alice', 'bob', 'carol']);
      expect(uids(orderForViewer(rows, 'carol')), ['alice', 'carol', 'bob']);
      expect(uids(orderForViewer(rows, 'alice')), ['alice', 'bob', 'carol']);
    });

    test('99 3 人 Alice、Bob 贏：兩個贏家都看到自己在最上面', () {
      final r = [
        ResultRow(uid: 'alice', name: 'Alice', rank: 1),
        ResultRow(uid: 'bob', name: 'Bob', rank: 1),
        ResultRow(uid: 'carol', name: 'Carol', rank: 2),
      ];
      expect(uids(orderForViewer(r, 'alice')), ['alice', 'bob', 'carol']);
      expect(uids(orderForViewer(r, 'bob')), ['bob', 'alice', 'carol']);
      expect(uids(orderForViewer(r, 'carol')), ['alice', 'bob', 'carol']);
    });

    test('名次不照輸入順序時也依名次排', () {
      final r = [
        ResultRow(uid: 'bob', name: 'Bob', rank: 2),
        ResultRow(uid: 'alice', name: 'Alice', rank: 1),
      ];
      expect(uids(orderForViewer(r, 'bob')), ['alice', 'bob']);
    });
  });

  group('大老二結算列', () {
    final state = BigTwoState(
      participants: [
        BigTwoPlayer(uid: 'alice', name: 'Alice', cards: const []),
        BigTwoPlayer(uid: 'bob', name: 'Bob', cards: const ['C3', 'D4']),
        BigTwoPlayer(uid: 'virtual_player1', name: 'virtual_player1', cards: const ['S2'], isVirtualPlayer: true),
      ],
      seats: const ['alice', 'bob'],
      currentPlayerId: '',
      winner: 'alice',
    );

    test('贏家第 1，其他真人第 2；虛擬玩家不列；牌是剩下的手牌，數字是張數', () {
      final rows = bigTwoResultRows(state, null);
      expect(uids(rows), ['alice', 'bob']);
      expect(rows.map((r) => r.rank), [1, 2]);
      expect(rows[1].cards, ['C3', 'D4']);
      expect(rows.map((r) => r.number), ['0', '2']);
      expect(rows.any((r) => r.left), isFalse, reason: '單機沒有房間成員，沒有人算離開');
    });

    test('不在房間成員裡的人標已離開', () {
      final rows = bigTwoResultRows(state, {'alice'});
      expect(rows.firstWhere((r) => r.uid == 'bob').left, isTrue);
      expect(rows.firstWhere((r) => r.uid == 'alice').left, isFalse);
    });
  });

  group('99 結算列', () {
    final state = Poker99State(
      participants: [
        PokerPlayer(uid: 'alice', name: 'Alice', cards: const ['C3']),
        PokerPlayer(uid: 'bob', name: 'Bob', cards: const ['D9']),
        PokerPlayer(uid: 'carol', name: 'Carol', cards: const ['S9', 'H8']),
      ],
      seats: const ['alice', 'bob', 'carol'],
      currentPlayerId: 'carol',
      winner: 'alice, bob',
    );

    test('winner 裡的 uid 第 1，其他人第 2；牌是剩下的手牌，不顯示數字', () {
      final rows = poker99ResultRows(state, {'alice', 'bob', 'carol'});
      expect(rows.map((r) => (r.uid, r.rank)), [('alice', 1), ('bob', 1), ('carol', 2)]);
      expect(rows[2].cards, ['S9', 'H8']);
      expect(rows.every((r) => r.number == null), isTrue);
      expect(rows.any((r) => r.left), isFalse);
    });

    test('不在房間成員裡的人標已離開', () {
      expect(poker99ResultRows(state, {'alice', 'bob'}).firstWhere((r) => r.uid == 'carol').left, isTrue);
    });
  });

  group('接龍結算列', () {
    // 分數：me 0、p2 13、bot_1 5 → 名次 me、bot_1、p2
    final state = SevensState(
      participants: [
        SevensPlayer(uid: 'me', name: 'Me', cards: const []),
        SevensPlayer(uid: 'p2', name: 'P2', cards: const [], coveredCards: const ['C13']),
        SevensPlayer(uid: 'bot_1', name: 'Bot 1', cards: const [], coveredCards: const ['D2', 'S3'], isBot: true),
      ],
      seats: const ['me', 'p2', 'bot_1'],
      currentPlayerId: 'me',
      starterId: 'me',
      winner: 'me',
    );

    test('照既有名次，每人不同；牌是蓋牌，數字是分數', () {
      final rows = sevensResultRows(state, SevensDelegate(), null);
      expect(rows.map((r) => (r.uid, r.rank, r.number)), [('me', 1, '0'), ('bot_1', 2, '5'), ('p2', 3, '13')]);
      expect(rows[1].cards, ['D2', 'S3']);
    });

    test('電腦玩家不在房間成員裡也不算離開', () {
      final rows = sevensResultRows(state, SevensDelegate(), {'me'});
      expect(rows.firstWhere((r) => r.uid == 'bot_1').left, isFalse);
      expect(rows.firstWhere((r) => r.uid == 'p2').left, isTrue);
    });
  });

  group('21點結算列', () {
    // 總分 me 3、p2 3、bot_1 1 → 名次 1、1、3
    final state = BlackjackState(
      participants: [
        BlackjackPlayer(uid: 'me', name: 'Me', cards: const ['S10', 'S9'], stood: true, score: 3),
        BlackjackPlayer(uid: 'p2', name: 'P2', cards: const ['D10', 'D8'], stood: true, score: 3),
        BlackjackPlayer(uid: 'bot_1', name: 'Bot 1', cards: const ['C10', 'C9', 'C5'], stood: true, score: 1, isBot: true),
      ],
      seats: const ['me', 'p2', 'bot_1'],
      deck: const [],
      round: 5,
      winner: 'me,p2',
    );

    test('名次依總分，同分同名次；牌是第 5 回合的牌，數字是總分', () {
      final rows = blackjackResultRows(state, BlackjackDelegate(), null);
      expect(rows.map((r) => (r.uid, r.rank, r.number)), [('me', 1, '3'), ('p2', 1, '3'), ('bot_1', 3, '1')]);
      expect(rows[2].cards, ['C10', 'C9', 'C5']);
    });

    test('不在房間成員裡的真人算離開，電腦玩家不算', () {
      final rows = blackjackResultRows(state, BlackjackDelegate(), {'me'});
      expect(rows.firstWhere((r) => r.uid == 'p2').left, isTrue);
      expect(rows.firstWhere((r) => r.uid == 'bot_1').left, isFalse);
    });
  });
}

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';

/// 21 點規則，見 docs/specs/blackjack-rules.md。
/// 牌的代碼是花色 + 點數：S1 = ♠A、H10 = ♥10、C13 = ♣K。
void main() {
  Room makeRoom(int count) => Room(
        creatorUid: 'p1',
        managerUid: 'p1',
        title: 'blackjack',
        maxPlayers: 6,
        state: 'open',
        body: '',
        matchMode: '',
        visibility: 'public',
        randomizeSeats: false,
        participants: List.generate(count, (i) => ParticipantInfo(id: 'p${i + 1}', name: 'P${i + 1}')),
      );

  final room = makeRoom(2);
  late BlackjackDelegate delegate;

  /// [hands] 的順序就是座位順序；[stood] 裡的人這回合已停，[decisions] 是這一步已做的決定。
  BlackjackState stateWith({
    required Map<String, List<String>> hands,
    List<String> deck = const [],
    Set<String> stood = const {},
    Map<String, String> decisions = const {},
    Map<String, int> scores = const {},
    int round = 1,
  }) {
    final ids = hands.keys.toList();
    return BlackjackState(
      participants: [
        for (final id in ids)
          BlackjackPlayer(
            uid: id,
            name: id.toUpperCase(),
            cards: hands[id]!,
            stood: stood.contains(id),
            decision: decisions[id] ?? '',
            score: scores[id] ?? 0,
          ),
      ],
      seats: ids,
      deck: deck,
      round: round,
    );
  }

  BlackjackPlayer player(BlackjackState s, String uid) => s.participants.firstWhere((p) => p.uid == uid);

  /// 一副足夠下一回合發牌用的牌堆。
  final fullDeck = [for (final suit in 'SHDC'.split('')) for (var r = 1; r <= 13; r++) '$suit$r'];

  setUp(() {
    delegate = BlackjackDelegate(random: Random(1));
  });

  group('點數', () {
    test('2–9 照數字，10/J/Q/K 算 10', () {
      expect(BlackjackDelegate.pointsOf(['S2', 'H9']), 11);
      expect(BlackjackDelegate.pointsOf(['S10', 'H11', 'C12', 'D13']), 40);
    });

    test('A 加 10 不爆時算 11（軟牌），會爆時算 1', () {
      expect(BlackjackDelegate.pointsOf(['S1', 'H6']), 17);
      expect(BlackjackDelegate.isSoft(['S1', 'H6']), isTrue);
      expect(BlackjackDelegate.pointsOf(['S1', 'H6', 'C10']), 17);
      expect(BlackjackDelegate.isSoft(['S1', 'H6', 'C10']), isFalse);
    });

    test('兩張 A 是 12：只有一張能算 11', () {
      expect(BlackjackDelegate.pointsOf(['S1', 'D1']), 12);
      expect(BlackjackDelegate.isSoft(['S1', 'D1']), isTrue);
    });
  });

  group('開局', () {
    test('2 人：不補電腦玩家；每人 2 張，牌堆剩 48，52 張不重複；第 1 回合、總分 0', () {
      final s = delegate.initializeGame(room);
      expect(s.seats, ['p1', 'p2']);
      expect(s.participants.map((p) => p.cards.length), [2, 2]);
      expect(s.deck.length, 48);
      expect({...s.participants.expand((p) => p.cards), ...s.deck}.length, 52);
      expect(s.round, 1);
      expect(s.participants.every((p) => p.score == 0 && p.decision == ''), isTrue);
      expect(s.lastRound, isEmpty);
      expect(s.currentPlayerId, '');
      expect(s.winner, isNull);
    });

    test('1 人：補一個電腦玩家 bot_1（Bot 1、頭像 1）', () {
      final s = delegate.initializeGame(makeRoom(1));
      expect(s.seats, ['p1', 'bot_1']);
      final bot = player(s, 'bot_1');
      expect(bot.isBot, isTrue);
      expect(bot.name, 'Bot 1');
      expect(bot.avatarNumber, 1);
      expect(player(s, 'p1').isBot, isFalse);
    });

    test('6 人房也能開局，每人 2 張', () {
      final s = delegate.initializeGame(makeRoom(6));
      expect(s.participants.length, 6);
      expect(s.participants.every((p) => p.cards.length == 2), isTrue);
      expect(s.deck.length, 52 - 12);
    });

    test('房間要洗座位時座位被洗亂但人不變', () {
      final s = delegate.initializeGame(makeRoom(6).copyWith(randomizeSeats: true));
      expect(s.seats, unorderedEquals(['p1', 'p2', 'p3', 'p4', 'p5', 'p6']));
    });

    test('發牌順序：照座位每人一張，再一輪', () {
      final s = delegate.deal(room, ['S2', 'S3', 'S4', 'S5', 'S6']);
      expect(player(s, 'p1').cards, ['S2', 'S4']);
      expect(player(s, 'p2').cards, ['S3', 'S5']);
      expect(s.deck, ['S6']);
    });

    test('起手 21 的人直接停', () {
      final s = delegate.deal(room, ['S1', 'S3', 'S13', 'S5', ...fullDeck.skip(20)]);
      expect(player(s, 'p1').stood, isTrue);
      expect(player(s, 'p2').stood, isFalse);
    });
  });

  group('決定', () {
    test('決定後先記下來，別人還沒決定就不發牌', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S4', 'S5']}, deck: ['C2']);
      final n = delegate.processAction(room, s, 'hit', 'p1', {});
      expect(player(n, 'p1').decision, 'hit');
      expect(player(n, 'p1').cards, ['S2', 'S3']);
      expect(n.deck, ['C2']);
    });

    test('這一步已決定的人不能再送（不能改）', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S4', 'S5']}, decisions: {'p1': 'hit'});
      expect(delegate.processAction(room, s, 'stand', 'p1', {}), same(s));
    });

    test('這回合已停的人送決定：回傳原狀態', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['S4', 'S5']}, stood: {'p1'});
      expect(delegate.processAction(room, s, 'hit', 'p1', {}), same(s));
    });

    test('不在牌局裡的人送決定：回傳原狀態', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S4', 'S5']});
      expect(delegate.processAction(room, s, 'hit', 'x', {}), same(s));
    });
  });

  group('一步生效', () {
    test('最後一個人決定後一起生效：要牌的抽一張，停牌的停；決定清空', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S10', 'S8']}, deck: ['C2', 'C3'], decisions: {'p1': 'hit'});
      final n = delegate.processAction(room, s, 'stand', 'p2', {});
      expect(player(n, 'p1').cards, ['S2', 'S3', 'C2']);
      expect(player(n, 'p1').stood, isFalse);
      expect(player(n, 'p2').stood, isTrue);
      expect(n.deck, ['C3']);
      expect(n.participants.every((p) => p.decision == ''), isTrue);
      expect(n.round, 1);
    });

    test('好幾個人要牌：照座位順序抽，和誰先決定無關', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S4', 'S5']}, deck: ['C2', 'C3', 'C4'], decisions: {'p2': 'hit'});
      final n = delegate.processAction(room, s, 'hit', 'p1', {});
      expect(player(n, 'p1').cards.last, 'C2');
      expect(player(n, 'p2').cards.last, 'C3');
    });

    test('要牌後爆牌：這回合自動停；A 會改算 1 避免爆牌', () {
      final s = stateWith(
        hands: {'p1': ['S10', 'S9'], 'p2': ['D10', 'D9'], 'p3': ['C2', 'C3']},
        deck: ['C5', 'C1', 'H2'],
        decisions: {'p1': 'hit', 'p2': 'hit'},
      );
      final n = delegate.processAction(makeRoom(3), s, 'hit', 'p3', {});
      expect(BlackjackDelegate.pointsOf(player(n, 'p1').cards), 24);
      expect(player(n, 'p1').stood, isTrue, reason: '爆牌');
      expect(BlackjackDelegate.pointsOf(player(n, 'p2').cards), 20, reason: '♦10 ♦9 ♣A：A 算 1');
      expect(player(n, 'p2').stood, isFalse);
      expect(player(n, 'p3').cards.last, 'H2');
    });

    test('剛好 21 自動停', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['D4', 'D5']}, deck: ['C2', 'C3'], decisions: {'p2': 'hit'});
      final n = delegate.processAction(room, s, 'hit', 'p1', {});
      expect(player(n, 'p1').stood, isTrue);
    });

    test('已停的人不用等：剩下的人決定完就生效', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['D4', 'D5']}, deck: ['C2', 'C3'], stood: {'p1'});
      final n = delegate.processAction(room, s, 'hit', 'p2', {});
      expect(player(n, 'p2').cards, ['D4', 'D5', 'C2']);
    });
  });

  group('回合結束', () {
    test('沒爆牌的最高點 +1；記下這回合的牌與得分；進下一回合重新發牌', () {
      // p1 停在 19，p2 停牌 18
      final s = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['D10', 'D8']}, deck: fullDeck.skip(20).toList(), stood: {'p1'});
      final n = delegate.processAction(room, s, 'stand', 'p2', {});
      expect(player(n, 'p1').score, 1);
      expect(player(n, 'p2').score, 0);
      expect(n.round, 2);
      expect(n.lastRound.map((r) => (r.uid, r.cards.join(' '), r.scored)), [
        ('p1', 'S10 S9', true),
        ('p2', 'D10 D8', false),
      ]);
      expect(n.participants.every((p) => p.cards.length == 2), isTrue, reason: '重新發牌');
      expect(n.deck.length, 48, reason: '新的一副牌');
      expect(n.participants.where((p) => p.stood).every((p) => BlackjackDelegate.pointsOf(p.cards) == 21), isTrue,
          reason: '只有起手 21 的人一開始就停');
      expect(n.winner, isNull);
    });

    test('同點最高的人都 +1', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['D10', 'D9']}, stood: {'p1'}, scores: {'p1': 2});
      final n = delegate.processAction(room, s, 'stand', 'p2', {});
      expect(player(n, 'p1').score, 3);
      expect(player(n, 'p2').score, 1);
    });

    test('爆牌的人不算最高：p1 爆 24，p2 12 得分', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9', 'S5'], 'p2': ['D10', 'D2']}, stood: {'p1'});
      final n = delegate.processAction(room, s, 'stand', 'p2', {});
      expect(player(n, 'p1').score, 0);
      expect(player(n, 'p2').score, 1);
    });

    test('所有人都爆牌：沒有人加分', () {
      final s = stateWith(hands: {'p1': ['S10', 'S9', 'S5'], 'p2': ['D10', 'D9']}, deck: ['C5', ...fullDeck.skip(20)], stood: {'p1'});
      final n = delegate.processAction(room, s, 'hit', 'p2', {});
      expect(n.participants.every((p) => p.score == 0), isTrue);
      expect(n.lastRound.every((r) => !r.scored), isTrue);
      expect(n.round, 2);
    });
  });

  group('結束與名次', () {
    /// 第 5 回合，p2 最後停牌：p1 19、p2 18、p3 已停 17。
    BlackjackState lastStep(Map<String, int> scores) => stateWith(
          hands: {'p1': ['S10', 'S9'], 'p2': ['D10', 'D8'], 'p3': ['C10', 'C7']},
          stood: {'p1', 'p3'},
          scores: scores,
          round: 5,
        );

    test('第 5 回合結束：遊戲結束，winner 是總分最高的人；牌留著給結算看', () {
      final n = delegate.processAction(makeRoom(3), lastStep({'p1': 1, 'p2': 3, 'p3': 0}), 'stand', 'p2', {});
      // p1 得分後 2，p2 3 → p2 贏
      expect(n.winner, 'p2');
      expect(n.round, 5);
      expect(player(n, 'p2').cards, ['D10', 'D8']);
      expect(n.lastRound.firstWhere((r) => r.uid == 'p1').scored, isTrue);
    });

    test('同分同名次，winner 依座位順序用逗號串起來', () {
      final n = delegate.processAction(makeRoom(3), lastStep({'p1': 2, 'p2': 3, 'p3': 0}), 'stand', 'p2', {});
      // p1 3、p2 3、p3 0
      expect(n.winner, 'p1,p2');
      expect(delegate.rankOf(n, 'p1'), 1);
      expect(delegate.rankOf(n, 'p2'), 1);
      expect(delegate.rankOf(n, 'p3'), 3);
    });

    test('結束後送決定：回傳原狀態', () {
      final s = lastStep({}).copyWith(winner: 'p1');
      expect(delegate.processAction(makeRoom(3), s, 'hit', 'p2', {}), same(s));
    });
  });

  group('重開', () {
    final finished = stateWith(hands: {'p1': ['S10', 'S9'], 'p2': ['S10', 'S8']}, stood: {'p1', 'p2'}, scores: {'p1': 3}, round: 5)
        .copyWith(winner: 'p1');

    test('進行中送重開：回傳原狀態', () {
      final s = stateWith(hands: {'p1': ['S2', 'S3'], 'p2': ['S4', 'S5']});
      expect(delegate.processAction(room, s, 'request_restart', 'p1', {}), same(s));
    });

    test('只有部分人請求：記下請求者', () {
      final n = delegate.processAction(room, finished, 'request_restart', 'p1', {});
      expect(n.restartRequesters, ['p1']);
      expect(n.winner, isNotNull);
    });

    test('所有真人都請求：重新開局，總分歸零、第 1 回合', () {
      final once = delegate.processAction(room, finished, 'request_restart', 'p1', {});
      final n = delegate.processAction(room, once, 'request_restart', 'p2', {});
      expect(n.restartRequesters, isEmpty);
      expect(n.round, 1);
      expect(n.winner, isNull);
      expect(n.participants.every((p) => p.score == 0 && p.cards.length == 2), isTrue);
    });

    test('單機：電腦玩家不用請求，自己一請求就重開', () {
      final solo = BlackjackState(
        participants: [
          BlackjackPlayer(uid: 'p1', name: 'P1', cards: const ['S10', 'S9'], stood: true),
          BlackjackPlayer(uid: 'bot_1', name: 'Bot 1', cards: const ['D10', 'D8'], stood: true, isBot: true),
        ],
        seats: const ['p1', 'bot_1'],
        deck: const [],
        round: 5,
        winner: 'p1',
      );
      final n = delegate.processAction(makeRoom(1), solo, 'request_restart', 'p1', {});
      expect(n.round, 1);
      expect(n.winner, isNull);
    });
  });
}

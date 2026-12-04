import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';

/// 接龍規則，見 docs/specs/sevens-rules.md；對應分鏡 explain/images/接龍/接龍-測試.png 的 T1–T4。
/// 房間不到 4 人時補電腦玩家到 4 座位。
void main() {
  Room makeRoom(int count) => Room(
        creatorUid: 'p1',
        managerUid: 'p1',
        title: 'sevens',
        maxPlayers: 4,
        state: 'open',
        body: '',
        matchMode: '',
        visibility: 'public',
        randomizeSeats: false,
        participants: List.generate(count, (i) => ParticipantInfo(id: 'p${i + 1}', name: 'P${i + 1}')),
      );

  final room = makeRoom(4);
  late SevensDelegate delegate;

  /// 4 位玩家 p1–p4，輪到 [current]；[hands] 沒給的人手牌為空。
  SevensState stateWith({
    required Map<String, List<String>> hands,
    List<String> table = const [],
    String current = 'p1',
    String starter = 'p1',
    Map<String, List<String>> covered = const {},
  }) {
    return SevensState(
      participants: [
        for (final id in ['p1', 'p2', 'p3', 'p4'])
          SevensPlayer(
            uid: id,
            name: id.toUpperCase(),
            cards: hands[id] ?? const [],
            coveredCards: covered[id] ?? const [],
          ),
      ],
      seats: const ['p1', 'p2', 'p3', 'p4'],
      currentPlayerId: current,
      starterId: starter,
      tableCards: table,
    );
  }

  SevensPlayer player(SevensState s, String uid) => s.participants.firstWhere((p) => p.uid == uid);

  setUp(() {
    delegate = SevensDelegate();
  });

  group('開局', () {
    test('4 人各 13 張，52 張不重複，先手持有♠7', () {
      final s = SevensDelegate(random: Random(1)).initializeGame(room);
      expect(s.participants.map((p) => p.cards.length), [13, 13, 13, 13]);
      final all = s.participants.expand((p) => p.cards).toSet();
      expect(all.length, 52);
      expect(player(s, s.starterId).cards, contains('S7'));
      expect(s.currentPlayerId, s.starterId);
      expect(s.tableCards, isEmpty);
      expect(s.winner, isNull);
    });

    test('2 人房：座位後面補 bot_1、bot_2 到 4 座位，每人 13 張', () {
      final s = SevensDelegate(random: Random(2)).initializeGame(makeRoom(2));
      expect(s.seats, ['p1', 'p2', 'bot_1', 'bot_2']);
      expect(s.participants.map((p) => p.cards.length), [13, 13, 13, 13]);
      final bot = player(s, 'bot_2');
      expect((bot.name, bot.avatarNumber, bot.isBot), ('Bot 2', 2, true));
      expect(player(s, 'p1').isBot, isFalse);
    });

    test('3 人房補 1 個 bot', () {
      final s = SevensDelegate(random: Random(3)).initializeGame(makeRoom(3));
      expect(s.seats, ['p1', 'p2', 'p3', 'bot_1']);
    });

    test('單機房已有 bot_1–bot_3：不再補，仍標成電腦玩家', () {
      final solo = Room(
        creatorUid: 'me',
        managerUid: 'me',
        title: 'bot',
        maxPlayers: 4,
        state: 'open',
        body: '',
        matchMode: '',
        visibility: 'public',
        randomizeSeats: false,
        participants: [
          ParticipantInfo(id: 'bot_1', name: 'Bot 1', avatarNumber: 1),
          ParticipantInfo(id: 'me', name: 'Me'),
          ParticipantInfo(id: 'bot_2', name: 'Bot 2', avatarNumber: 2),
          ParticipantInfo(id: 'bot_3', name: 'Bot 3', avatarNumber: 3),
        ],
      );
      final s = SevensDelegate(random: Random(6)).initializeGame(solo);
      expect(s.seats, ['bot_1', 'me', 'bot_2', 'bot_3']);
      expect(s.participants.where((p) => p.isBot).map((p) => p.uid), ['bot_1', 'bot_2', 'bot_3']);
    });

    test('手牌依花色 ♠♥♣♦、同花色點數由小到大排序', () {
      final s = SevensDelegate(random: Random(4)).initializeGame(room);
      const suitOrder = 'SHCD';
      for (final p in s.participants) {
        final keys = p.cards.map((c) => suitOrder.indexOf(c[0]) * 100 + int.parse(c.substring(1))).toList();
        expect(keys, List.of(keys)..sort(), reason: '${p.uid}: ${p.cards}');
      }
    });

    test('同一個種子發出同一副牌', () {
      final a = SevensDelegate(random: Random(5)).initializeGame(room);
      final b = SevensDelegate(random: Random(5)).initializeGame(room);
      expect(a.toJson(), b.toJson());
    });
  });

  group('能出的牌 playableCards（T2）', () {
    test('桌面空：只有♠7', () {
      final s = stateWith(hands: {'p1': ['S7', 'H7', 'S8']});
      expect(delegate.playableCards(s, ['S7', 'H7', 'S8']), ['S7']);
    });

    test('只有♠7 時：其他 7 與♠6、♠8 可以，♠9 跳號不行', () {
      final s = stateWith(hands: {}, table: ['S7']);
      expect(delegate.playableCards(s, ['H7', 'S8', 'S6', 'S9']), unorderedEquals(['H7', 'S8', 'S6']));
    });

    test('兩端相鄰的同花色、未出的 7 可以；跳號不行', () {
      final s = stateWith(hands: {}, table: ['S7', 'S8', 'S6', 'S9', 'S5', 'H7']);
      expect(
        delegate.playableCards(s, ['S4', 'S10', 'H6', 'H8', 'C7', 'D7', 'H10', 'S3']),
        unorderedEquals(['S4', 'S10', 'H6', 'H8', 'C7', 'D7']),
      );
    });

    test('A 和 K 要接到才能出', () {
      final s = stateWith(hands: {}, table: ['S7', 'S6', 'S5', 'S4', 'S3', 'S2', 'S8', 'S9', 'S10', 'S11', 'S12']);
      expect(delegate.playableCards(s, ['S1', 'S13', 'H1', 'H13']), unorderedEquals(['S1', 'S13']));
    });
  });

  group('出牌 play_card', () {
    test('T1 第一手不是♠7 被拒，狀態不變', () {
      final s = stateWith(hands: {'p1': ['S7', 'H7']});
      final next = delegate.processAction(room, s, 'play_card', 'p1', {'card': 'H7'});
      expect(next.toJson(), s.toJson());
    });

    test('T1 第一手出♠7：上桌、離開手牌、輪到下一位', () {
      final s = stateWith(hands: {'p1': ['S7', 'H7'], 'p2': ['H1']});
      final next = delegate.processAction(room, s, 'play_card', 'p1', {'card': 'S7'});
      expect(next.tableCards, ['S7']);
      expect(player(next, 'p1').cards, ['H7']);
      expect(next.lastPlayedCard, 'S7');
      expect(next.lastPlayedById, 'p1');
      expect(next.currentPlayerId, 'p2');
    });

    test('不是自己的回合、牌不在手上、跳號都被拒', () {
      final s = stateWith(hands: {'p1': ['S9', 'S8'], 'p2': ['S6']}, table: ['S7']);
      for (final (pid, card) in [('p2', 'S6'), ('p1', 'S6'), ('p1', 'S9')]) {
        final next = delegate.processAction(room, s, 'play_card', pid, {'card': card});
        expect(next.toJson(), s.toJson(), reason: '$pid 出 $card');
      }
    });

    test('出牌後 lastActionWasCover 變回 false', () {
      final s = stateWith(hands: {'p1': ['S8'], 'p2': ['H1']}, table: ['S7']);
      final covered = s.copyWith(participants: [
        player(s, 'p1').copyWith(lastActionWasCover: true),
        ...s.participants.skip(1),
      ]);
      final next = delegate.processAction(room, covered, 'play_card', 'p1', {'card': 'S8'});
      expect(player(next, 'p1').lastActionWasCover, isFalse);
    });
  });

  group('蓋牌 cover_card（T3）', () {
    test('手上有能出的牌時蓋牌被拒', () {
      final s = stateWith(hands: {'p1': ['S10', 'H2'], 'p2': ['H1']}, table: ['S7', 'S8', 'S9']);
      final next = delegate.processAction(room, s, 'cover_card', 'p1', {'card': 'H2'});
      expect(next.toJson(), s.toJson());
    });

    test('沒有能出的牌時可以蓋任一張：進自己的蓋牌、桌面不變、輪到下一位', () {
      final s = stateWith(hands: {'p1': ['C13', 'D2'], 'p2': ['H1']}, table: ['S7', 'S8', 'S9']);
      final next = delegate.processAction(room, s, 'cover_card', 'p1', {'card': 'D2'});
      expect(player(next, 'p1').cards, ['C13']);
      expect(player(next, 'p1').coveredCards, ['D2']);
      expect(player(next, 'p1').lastActionWasCover, isTrue);
      expect(next.tableCards, s.tableCards);
      expect(next.lastPlayedCard, s.lastPlayedCard);
      expect(next.lastPlayedById, s.lastPlayedById);
      expect(next.currentPlayerId, 'p2');
    });

    test('蓋不在手上的牌被拒', () {
      final s = stateWith(hands: {'p1': ['C13'], 'p2': ['H1']}, table: ['S7']);
      final next = delegate.processAction(room, s, 'cover_card', 'p1', {'card': 'D2'});
      expect(next.toJson(), s.toJson());
    });
  });

  group('回合與結束（T4）', () {
    test('手牌用完的人被跳過', () {
      final s = stateWith(hands: {'p1': ['S8'], 'p2': [], 'p3': ['H1']}, table: ['S7']);
      final next = delegate.processAction(room, s, 'play_card', 'p1', {'card': 'S8'});
      expect(next.currentPlayerId, 'p3');
    });

    test('最後一張用掉就結束，贏家是名次第一', () {
      // p1 出完最後一張；分數 p1=0、p2=13、p3=1、p4=5
      final s = stateWith(
        hands: {'p1': ['S8']},
        table: ['S7'],
        covered: {'p2': ['C13'], 'p3': ['H1'], 'p4': ['D5']},
      );
      final next = delegate.processAction(room, s, 'play_card', 'p1', {'card': 'S8'});
      expect(next.winner, 'p1');
      expect(delegate.ranking(next), ['p1', 'p3', 'p4', 'p2']);
    });

    test('結束後只接受重開請求', () {
      final s = stateWith(hands: {'p2': ['H1']}, table: ['S7']).copyWith(winner: 'p1', currentPlayerId: 'p2');
      final next = delegate.processAction(room, s, 'cover_card', 'p2', {'card': 'H1'});
      expect(next.toJson(), s.toJson());
    });
  });

  group('計分與名次', () {
    test('分數＝蓋牌點數和，A=1、J=11、Q=12、K=13', () {
      final p = SevensPlayer(uid: 'x', name: 'X', cards: const [], coveredCards: const ['S1', 'H11', 'C12', 'D13']);
      expect(delegate.scoreOf(p), 37);
      expect(delegate.scoreOf(SevensPlayer(uid: 'y', name: 'Y', cards: const [])), 0);
    });

    test('同分時蓋牌張數少的在前', () {
      final s = stateWith(hands: {}, covered: {'p1': ['S2', 'S4'], 'p2': ['S6']});
      // p1、p2 都 6 分；p3、p4 都 0 分
      expect(delegate.ranking(s), ['p3', 'p4', 'p2', 'p1']);
    });

    test('分數與張數都一樣時，輪序上離先手近的在前', () {
      final s = stateWith(hands: {}, starter: 'p3', covered: {'p1': ['S5'], 'p2': ['H5'], 'p3': ['C5'], 'p4': ['D5']});
      expect(delegate.ranking(s), ['p3', 'p4', 'p1', 'p2']);
    });
  });

  group('重開', () {
    // p1、p2 是真人，bot_1、bot_2 是補位的電腦玩家
    final room2 = makeRoom(2);
    final finished = SevensState(
      participants: [
        SevensPlayer(uid: 'p1', name: 'P1', cards: const []),
        SevensPlayer(uid: 'p2', name: 'P2', cards: const []),
        SevensPlayer(uid: 'bot_1', name: 'Bot 1', cards: const [], isBot: true),
        SevensPlayer(uid: 'bot_2', name: 'Bot 2', cards: const [], isBot: true),
      ],
      seats: const ['p1', 'p2', 'bot_1', 'bot_2'],
      currentPlayerId: 'p1',
      starterId: 'p1',
      winner: 'p1',
    );

    test('還有真人沒同意：只記下請求', () {
      final next = delegate.processAction(room2, finished, 'request_restart', 'p2', {});
      expect(next.restartRequesters, ['p2']);
      expect(next.winner, 'p1');
    });

    test('所有真人同意就重開，電腦玩家不用請求', () {
      var s = finished;
      for (final id in ['p1', 'p2']) {
        s = delegate.processAction(room2, s, 'request_restart', id, {});
      }
      expect(s.winner, isNull);
      expect(s.tableCards, isEmpty);
      expect(s.seats, ['p1', 'p2', 'bot_1', 'bot_2']);
      expect(s.participants.map((p) => p.cards.length), [13, 13, 13, 13]);
      expect(s.restartRequesters, isEmpty);
    });
  });
}

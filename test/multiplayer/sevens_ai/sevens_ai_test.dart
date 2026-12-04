import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/room_state.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/sevens_ai/sevens_ai.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';

/// 接龍電腦玩家的策略，見 docs/specs/sevens-ai.md；對應分鏡 explain/images/接龍/接龍-測試.png 的 T5、T6。
void main() {
  late SevensAI ai;

  setUp(() {
    ai = SevensAI(aiUserId: 'bot_1', delegate: SevensDelegate(), onAction: (_) {});
  });

  SevensState stateWith(List<String> table, {List<String> hand = const [], List<String> covered = const []}) {
    return SevensState(
      participants: [SevensPlayer(uid: 'bot_1', name: 'Bot 1', cards: hand, coveredCards: covered)],
      seats: const ['bot_1'],
      currentPlayerId: 'bot_1',
      starterId: 'bot_1',
      tableCards: table,
    );
  }

  group('出牌 choosePlay（T5）', () {
    // 每組：桌面、手牌 → 期待出的牌
    final cases = <(String, List<String>, List<String>, String)>[
      ('離 7 近的先出', ['S7', 'S8', 'S9', 'H7'], ['S10', 'H6', 'D13'], 'H6'),
      ('一樣近先出大的', ['S7', 'H7'], ['S8', 'H6'], 'S8'),
      ('7 差 0 最近', ['S7', 'S8', 'S9'], ['S10', 'C7'], 'C7'),
      ('同點數比花色 ♠>♥>♦>♣', ['S7'], ['C7', 'D7', 'H7'], 'H7'),
      ('A、K 都差 6，先出 K', ['S7', 'S6', 'S5', 'S4', 'S3', 'S2', 'H7', 'H8', 'H9', 'H10', 'H11', 'H12'], ['S1', 'H13'], 'H13'),
      ('只從能出的牌挑：♥9 跳號不選', ['S7', 'S8', 'S9', 'H7'], ['S10', 'H9'], 'S10'),
    ];
    for (final (name, table, hand, expected) in cases) {
      test(name, () {
        expect(ai.choosePlay(stateWith(table, hand: hand), hand), expected);
      });
    }

    test('沒有能出的牌回傳 null', () {
      expect(ai.choosePlay(stateWith(['S7'], hand: ['H1']), ['H1']), isNull);
    });
  });

  group('蓋牌 chooseCover（T6）', () {
    test('先蓋死牌：自己蓋過♥9，♥J 永遠出不了，即使♦A 成本更低', () {
      final s = stateWith(['S7', 'S8', 'S9', 'H7'], hand: ['D1', 'H11'], covered: ['H9']);
      expect(ai.chooseCover(s, s.participants.single), 'H11');
    });

    test('死牌也包含自己蓋掉的 7 那一整列', () {
      final s = stateWith(['S7'], hand: ['D1', 'C2'], covered: ['C7']);
      expect(ai.chooseCover(s, s.participants.single), 'C2');
    });

    test('沒有死牌：選成本最低（♥A=1、♥2=2+1、♣K=13、♦9=9）', () {
      final s = stateWith(['S7', 'S8', 'S9', 'H7', 'H8'], hand: ['H1', 'H2', 'C13', 'D9']);
      expect(ai.chooseCover(s, s.participants.single), 'H1');
    });

    test('擋住自己的牌算進成本：♥8 ♥9 ♥10 蓋最外側的♥10', () {
      final s = stateWith(['S7', 'S8', 'S9'], hand: ['H8', 'H9', 'H10']);
      expect(ai.chooseCover(s, s.participants.single), 'H10');
    });

    test('成本一樣時比花色 ♠>♥>♦>♣', () {
      final s = stateWith(['S7', 'S8', 'S9', 'S10', 'S11', 'S12', 'S13', 'S6', 'S5', 'S4'], hand: ['D2', 'H2', 'C2']);
      expect(ai.chooseCover(s, s.participants.single), 'H2');
    });
  });

  group('觸發時機（單機）', () {
    final roomState = RoomState(
      room: Room(
        creatorUid: 'me',
        managerUid: 'me',
        title: 'bot',
        maxPlayers: 2,
        state: '',
        body: '',
        matchMode: '',
        visibility: '',
        randomizeSeats: false,
        participants: [ParticipantInfo(id: 'bot_1', name: 'Bot 1'), ParticipantInfo(id: 'me', name: 'Me')],
      ),
      requests: [],
      responses: [],
    );
    final myTurnState = SevensState(
      participants: [
        SevensPlayer(uid: 'bot_1', name: 'Bot 1', cards: const ['S8', 'H1'], isBot: true),
        SevensPlayer(uid: 'me', name: 'Me', cards: const ['C1']),
      ],
      seats: const ['bot_1', 'me'],
      currentPlayerId: 'bot_1',
      starterId: 'me',
      tableCards: const ['S7'],
    );
    TurnBasedGameState<SevensState> game(SevensState s, GameStatus status) =>
        TurnBasedGameState(gameStatus: status, currentPlayerId: s.currentPlayerId, customState: s);

    late List<SevensState> actions;
    setUp(() {
      actions = [];
      ai = SevensAI(aiUserId: 'bot_1', delegate: SevensDelegate(), onAction: actions.add);
    });

    test('輪到自己：約 0.3 秒後送出出牌後的狀態', () async {
      ai.updateState(game(myTurnState, GameStatus.playing), roomState);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(actions, isEmpty, reason: '要等 300 ms');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(actions.single.tableCards, ['S7', 'S8']);
      expect(actions.single.currentPlayerId, 'me');
    });

    test('dispose 後不動作', () async {
      ai.updateState(game(myTurnState, GameStatus.playing), roomState);
      ai.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(actions, isEmpty);
    });

    test('不是自己的回合、或遊戲已結束時不動作（不請求重開）', () async {
      ai.updateState(game(myTurnState.copyWith(currentPlayerId: 'me'), GameStatus.playing), roomState);
      ai.updateState(game(myTurnState.copyWith(winner: 'me'), GameStatus.finished), roomState);
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(actions, isEmpty);
    });
  });
}

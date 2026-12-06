import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/multiplayer/blackjack_ai/blackjack_ai.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';

/// 21 點電腦玩家，見 docs/specs/blackjack-rules.md「電腦玩家」。
void main() {
  group('決定 choose', () {
    final cases = <(String, List<String>, String)>[
      ('16 要牌', ['S10', 'S6'], 'hit'),
      ('硬 17 停', ['S10', 'S7'], 'stand'),
      ('軟 17 也停', ['S1', 'S6'], 'stand'),
      ('軟 16 要牌', ['S1', 'S5'], 'hit'),
      ('20 停', ['S10', 'H13'], 'stand'),
    ];
    for (final (name, cards, expected) in cases) {
      test(name, () => expect(BlackjackAI.choose(cards), expected));
    }
  });

  group('觸發時機', () {
    late List<String> actions;
    late BlackjackAI ai;

    setUp(() {
      actions = [];
      ai = BlackjackAI(aiUserId: 'bot_1', onAction: actions.add);
    });

    TurnBasedGameState<BlackjackState> game({bool stood = false, String decision = '', String? winner}) {
      final s = BlackjackState(
        participants: [
          BlackjackPlayer(uid: 'me', name: 'Me', cards: const ['C2', 'C3']),
          BlackjackPlayer(uid: 'bot_1', name: 'Bot 1', cards: const ['S10', 'S6'], isBot: true, stood: stood, decision: decision),
        ],
        seats: const ['me', 'bot_1'],
        deck: const [],
        round: 1,
        winner: winner,
      );
      return TurnBasedGameState(
        gameStatus: winner == null ? GameStatus.playing : GameStatus.finished,
        currentPlayerId: '',
        customState: s,
      );
    }

    test('這一步還沒決定：約 0.3 秒後回報決定', () async {
      ai.updateState(game());
      await Future<void>.delayed(const Duration(milliseconds: 100));
      expect(actions, isEmpty, reason: '要等 300 ms');
      await Future<void>.delayed(const Duration(milliseconds: 300));
      expect(actions, ['hit']);
    });

    test('思考中又收到新狀態：只回報一次', () async {
      ai.updateState(game());
      ai.updateState(game());
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(actions, ['hit']);
    });

    test('已決定、已停或遊戲結束時不動作（不請求重開）', () async {
      ai.updateState(game(decision: 'hit'));
      ai.updateState(game(stood: true));
      ai.updateState(game(winner: 'me'));
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(actions, isEmpty);
    });

    test('dispose 後不動作', () async {
      ai.updateState(game());
      ai.dispose();
      await Future<void>.delayed(const Duration(milliseconds: 400));
      expect(actions, isEmpty);
    });
  });
}

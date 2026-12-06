import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';

/// 21 點電腦玩家，見 docs/specs/blackjack-rules.md「電腦玩家」。
///
/// 大家同時決定，思考期間別人可能已經改了狀態，所以只回報動作名稱，
/// 由控制器套用在最新的狀態上（docs/specs/bot-mode.md「機器人動作」）。
class BlackjackAI {
  final String aiUserId;
  final void Function(String action) onAction;

  bool _isDisposed = false;
  bool _isThinking = false;

  BlackjackAI({required this.aiUserId, required this.onAction});

  /// 點數 < 17 要牌，≥ 17 停（軟 17 也停）。
  static String choose(List<String> cards) => BlackjackDelegate.pointsOf(cards) < 17 ? 'hit' : 'stand';

  /// 這一步還沒決定、這回合還沒停時，等 300 ms 再回報；遊戲結束不動作（重開只需要真人同意）。
  void updateState(TurnBasedGameState<BlackjackState> gameState) {
    if (_isDisposed || _isThinking || gameState.gameStatus != GameStatus.playing) return;
    final me = gameState.customState.participants.where((p) => p.uid == aiUserId).firstOrNull;
    if (me == null || me.stood || me.decision.isNotEmpty) return;
    _think(me.cards);
  }

  Future<void> _think(List<String> cards) async {
    _isThinking = true;
    await Future.delayed(const Duration(milliseconds: 300));
    _isThinking = false;
    if (_isDisposed) return;
    onAction(choose(cards));
  }

  void dispose() {
    _isDisposed = true;
  }
}

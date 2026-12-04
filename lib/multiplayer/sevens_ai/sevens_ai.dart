import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/room_state.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';

/// 接龍電腦玩家，策略見 docs/specs/sevens-ai.md。
class SevensAI {
  /// 同點數時比花色：♠ > ♥ > ♦ > ♣。
  static const _suitStrength = 'SHDC';

  final String aiUserId;
  final SevensDelegate _delegate;
  final void Function(SevensState state) onAction;

  bool _isDisposed = false;
  bool _isProcessingTurn = false;

  SevensAI({
    required this.aiUserId,
    required SevensDelegate delegate,
    required this.onAction,
  }) : _delegate = delegate;

  /// 遊戲進行中且輪到自己時，等 300 ms 再出牌或蓋牌；遊戲結束不動作（重開只需要真人同意）。
  void updateState(TurnBasedGameState<SevensState> gameState, RoomState roomState) {
    if (_isDisposed || _isProcessingTurn) return;
    if (gameState.gameStatus != GameStatus.playing || gameState.currentPlayerId != aiUserId) return;
    _performTurn(gameState.customState, roomState.room!);
  }

  Future<void> _performTurn(SevensState state, Room room) async {
    _isProcessingTurn = true;
    try {
      await Future.delayed(const Duration(milliseconds: 300));
      if (_isDisposed || state.currentPlayerId != aiUserId) return;
      final me = state.participants.firstWhere((p) => p.uid == aiUserId);
      if (me.cards.isEmpty) return;
      final (action, card) = decide(state, me);
      onAction(_delegate.processAction(room, state, action, aiUserId, {'card': card}));
    } finally {
      _isProcessingTurn = false;
    }
  }

  /// 有能出的牌就出（`play_card`），否則蓋牌（`cover_card`）。
  (String, String) decide(SevensState state, SevensPlayer me) {
    final play = choosePlay(state, me.cards);
    return play != null ? ('play_card', play) : ('cover_card', chooseCover(state, me));
  }

  void dispose() {
    _isDisposed = true;
  }

  static int _distance(String card) => (SevensDelegate.rankOf(card) - 7).abs();

  static int _bySuit(String a, String b) => _suitStrength.indexOf(a[0]).compareTo(_suitStrength.indexOf(b[0]));

  /// 能出的牌裡離 7 最近的；一樣近出大的；再比花色。沒有能出的牌回傳 null。
  String? choosePlay(SevensState state, List<String> hand) {
    final playable = _delegate.playableCards(state, hand);
    if (playable.isEmpty) return null;
    playable.sort((a, b) {
      final byDistance = _distance(a).compareTo(_distance(b));
      if (byDistance != 0) return byDistance;
      final byRank = SevensDelegate.rankOf(b).compareTo(SevensDelegate.rankOf(a));
      if (byRank != 0) return byRank;
      return _bySuit(a, b);
    });
    return playable.first;
  }

  /// 有死牌只在死牌裡挑；選成本最低的，成本一樣比花色。
  String chooseCover(SevensState state, SevensPlayer me) {
    final dead = me.cards.where((c) => me.coveredCards.any((k) => _isOutward(c, from: k))).toList();
    final candidates = dead.isNotEmpty ? dead : me.cards;

    int cost(String card) {
      if (dead.isNotEmpty) return SevensDelegate.rankOf(card);
      final blocked = me.cards.where((c) => c != card && _isOutward(c, from: card));
      return SevensDelegate.rankOf(card) + blocked.map(SevensDelegate.rankOf).fold(0, (a, b) => a + b);
    }

    final sorted = List.of(candidates)
      ..sort((a, b) {
        final byCost = cost(a).compareTo(cost(b));
        return byCost != 0 ? byCost : _bySuit(a, b);
      });
    return sorted.first;
  }

  /// [card] 和 [from] 同花色，且在 [from] 的外側（離 7 更遠、同一邊；[from] 是 7 時兩邊都算）。
  static bool _isOutward(String card, {required String from}) {
    if (card[0] != from[0]) return false;
    final c = SevensDelegate.rankOf(card) - 7;
    final f = SevensDelegate.rankOf(from) - 7;
    return c * f >= 0 && c.abs() > f.abs();
  }
}

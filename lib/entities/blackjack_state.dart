import 'package:json_annotation/json_annotation.dart';
import '../multiplayer/turn_based_game_state.dart';
import 'blackjack_player.dart';

part 'blackjack_state.g.dart';

/// 上一個結束的回合裡一位玩家的牌與有沒有得分，見 docs/specs/blackjack-rules.md「回合結束」。
@JsonSerializable()
class RoundEntry {
  final String uid;
  final List<String> cards;
  final bool scored;

  RoundEntry({required this.uid, required this.cards, required this.scored});

  factory RoundEntry.fromJson(Map<String, dynamic> json) => _$RoundEntryFromJson(json);

  Map<String, dynamic> toJson() => _$RoundEntryToJson(this);
}

/// 21 點的對局狀態，欄位意義見 docs/specs/blackjack-rules.md「BlackjackState 欄位」。
@JsonSerializable(explicitToJson: true)
class BlackjackState implements TurnBasedCustomState {
  final List<BlackjackPlayer> participants;
  final List<String> seats;
  final List<String> deck;
  final int round;
  final List<RoundEntry> lastRound;

  /// 大家同時決定，沒有輪到誰。
  @override
  final String currentPlayerId;
  @override
  final String? winner;
  final List<String> restartRequesters;

  BlackjackState({
    required this.participants,
    required this.seats,
    required this.deck,
    required this.round,
    this.lastRound = const [],
    this.currentPlayerId = '',
    this.winner,
    this.restartRequesters = const [],
  });

  factory BlackjackState.fromJson(Map<String, dynamic> json) => _$BlackjackStateFromJson(json);

  Map<String, dynamic> toJson() => _$BlackjackStateToJson(this);

  BlackjackPlayer player(String uid) => participants.firstWhere((p) => p.uid == uid);

  BlackjackState copyWith({
    List<BlackjackPlayer>? participants,
    List<String>? deck,
    int? round,
    List<RoundEntry>? lastRound,
    String? winner,
    List<String>? restartRequesters,
  }) {
    return BlackjackState(
      participants: participants ?? this.participants,
      seats: seats,
      deck: deck ?? this.deck,
      round: round ?? this.round,
      lastRound: lastRound ?? this.lastRound,
      currentPlayerId: currentPlayerId,
      winner: winner ?? this.winner,
      restartRequesters: restartRequesters ?? this.restartRequesters,
    );
  }
}

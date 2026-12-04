import 'package:json_annotation/json_annotation.dart';
import '../multiplayer/turn_based_game_state.dart';
import 'sevens_player.dart';

part 'sevens_state.g.dart';

/// 接龍的對局狀態，欄位意義見 docs/specs/sevens-rules.md「SevensState 欄位」。
@JsonSerializable(explicitToJson: true)
class SevensState implements TurnBasedCustomState {
  final List<SevensPlayer> participants;
  final List<String> seats;
  @override
  final String currentPlayerId;
  final String starterId;
  final List<String> tableCards;
  final String lastPlayedCard;
  final String lastPlayedById;
  @override
  final String? winner;
  final List<String> restartRequesters;

  SevensState({
    required this.participants,
    required this.seats,
    required this.currentPlayerId,
    required this.starterId,
    this.tableCards = const [],
    this.lastPlayedCard = '',
    this.lastPlayedById = '',
    this.winner,
    this.restartRequesters = const [],
  });

  factory SevensState.fromJson(Map<String, dynamic> json) =>
      _$SevensStateFromJson(json);

  Map<String, dynamic> toJson() => _$SevensStateToJson(this);

  List<SevensPlayer> seatedPlayersList() {
    return seats
        .map((e) => participants.firstWhere((p) => p.uid == e))
        .toList();
  }

  SevensState copyWith({
    List<SevensPlayer>? participants,
    List<String>? seats,
    String? currentPlayerId,
    String? starterId,
    List<String>? tableCards,
    String? lastPlayedCard,
    String? lastPlayedById,
    String? winner,
    List<String>? restartRequesters,
  }) {
    return SevensState(
      participants: participants ?? this.participants,
      seats: seats ?? this.seats,
      currentPlayerId: currentPlayerId ?? this.currentPlayerId,
      starterId: starterId ?? this.starterId,
      tableCards: tableCards ?? this.tableCards,
      lastPlayedCard: lastPlayedCard ?? this.lastPlayedCard,
      lastPlayedById: lastPlayedById ?? this.lastPlayedById,
      winner: winner ?? this.winner,
      restartRequesters: restartRequesters ?? this.restartRequesters,
    );
  }
}

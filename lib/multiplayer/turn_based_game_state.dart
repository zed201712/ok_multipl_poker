import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_delegate.dart';
import 'dart:convert';

/// Interface for custom game states that can be managed by TurnBasedGameState.
abstract interface class TurnBasedCustomState {
  String get currentPlayerId;
  String? get winner;
}

/// Represents the generic state of a turn-based game.
///
/// @param T The type of the custom game state object, managed by a delegate.
class TurnBasedGameState<T extends TurnBasedCustomState> {
  final GameStatus gameStatus; // e.g., 'waiting', 'playing', 'finished'
  final String? currentPlayerId;
  final String? winner;
  final T customState;

  /// 房間目前 participants 的 uid；不寫進 body，單機模式為 null。見 docs/specs/turn-based-sync.md「對外介面」。
  final Set<String>? roomMemberIds;

  TurnBasedGameState({
    this.gameStatus = GameStatus.idle,
    this.currentPlayerId,
    this.winner,
    required this.customState,
    this.roomMemberIds,
  });

  /// Creates a copy of the state with new values.
  TurnBasedGameState<T> copyWith({
    GameStatus? gameStatus,
    String? currentPlayerId,
    String? winner,
    T? customState,
    Set<String>? roomMemberIds,
  }) {
    return TurnBasedGameState(
      gameStatus: gameStatus ?? this.gameStatus,
      currentPlayerId: currentPlayerId ?? this.currentPlayerId,
      winner: winner ?? this.winner,
      customState: customState ?? this.customState,
      roomMemberIds: roomMemberIds ?? this.roomMemberIds,
    );
  }

  /// Creates a TurnBasedGameState instance from a JSON object.
  /// Requires a delegate to deserialize the custom game state part.
  factory TurnBasedGameState.fromJson(
      Map<String, dynamic> json, TurnBasedGameDelegate<T> delegate) {
    String gameStatusName = json['gameStatus'] is String
        ? json['gameStatus']
        : "";
    return TurnBasedGameState(
      gameStatus: GameStateX.fromName(gameStatusName),
      currentPlayerId: json['currentPlayerId'] as String?,
      winner: json['winner'] as String?,
      customState:
          delegate.stateFromJson(json['customState'] as Map<String, dynamic>),
    );
  }

  /// Converts the TurnBasedGameState instance to a JSON object.
  /// Requires a delegate to serialize the custom game state part.
  Map<String, dynamic> toJson(TurnBasedGameDelegate<T> delegate) {
    return {
      'gameStatus': gameStatus.name,
      'currentPlayerId': currentPlayerId,
      'winner': winner,
      'customState': delegate.stateToJson(customState),
    };
  }

  String forPrintJson(TurnBasedGameDelegate<T> delegate) {
    final data ={
      'gameStatus': gameStatus.name,
      'currentPlayerId': currentPlayerId,
      'customState': delegate.stateToJson(customState)
    };
    final encoder = JsonEncoder.withIndent('  ', (object) {
      if (object is Timestamp) {
        return object.toDate().toIso8601String();
      }
      return object;
    });
    return encoder.convert(data);
  }

  // void printJson() {
  //   final data = {
  //     'rooms': _rooms.map((e) => e.toJson()).toList(),
  //     'requests': _requests.map((key, value) => MapEntry(key, value.map((e) => e.toJson()).toList())),
  //     'responses': _responses.map((key, value) => MapEntry(key, value.map((e) => e.toJson()).toList())),
  //   };
  //
  //   final encoder = JsonEncoder.withIndent('  ', (object) {
  //     if (object is Timestamp) {
  //       return object.toDate().toIso8601String();
  //     }
  //     return object;
  //   });
  //
  //   print(encoder.convert(data));
  // }
}

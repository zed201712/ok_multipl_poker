// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'blackjack_state.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

RoundEntry _$RoundEntryFromJson(Map<String, dynamic> json) => RoundEntry(
  uid: json['uid'] as String,
  cards: (json['cards'] as List<dynamic>).map((e) => e as String).toList(),
  scored: json['scored'] as bool,
);

Map<String, dynamic> _$RoundEntryToJson(RoundEntry instance) =>
    <String, dynamic>{
      'uid': instance.uid,
      'cards': instance.cards,
      'scored': instance.scored,
    };

BlackjackState _$BlackjackStateFromJson(Map<String, dynamic> json) =>
    BlackjackState(
      participants: (json['participants'] as List<dynamic>)
          .map((e) => BlackjackPlayer.fromJson(e as Map<String, dynamic>))
          .toList(),
      seats: (json['seats'] as List<dynamic>).map((e) => e as String).toList(),
      deck: (json['deck'] as List<dynamic>).map((e) => e as String).toList(),
      round: (json['round'] as num).toInt(),
      lastRound:
          (json['lastRound'] as List<dynamic>?)
              ?.map((e) => RoundEntry.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
      currentPlayerId: json['currentPlayerId'] as String? ?? '',
      winner: json['winner'] as String?,
      restartRequesters:
          (json['restartRequesters'] as List<dynamic>?)
              ?.map((e) => e as String)
              .toList() ??
          const [],
    );

Map<String, dynamic> _$BlackjackStateToJson(BlackjackState instance) =>
    <String, dynamic>{
      'participants': instance.participants.map((e) => e.toJson()).toList(),
      'seats': instance.seats,
      'deck': instance.deck,
      'round': instance.round,
      'lastRound': instance.lastRound.map((e) => e.toJson()).toList(),
      'currentPlayerId': instance.currentPlayerId,
      'winner': instance.winner,
      'restartRequesters': instance.restartRequesters,
    };

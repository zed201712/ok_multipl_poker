// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sevens_state.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SevensState _$SevensStateFromJson(Map<String, dynamic> json) => SevensState(
  participants: (json['participants'] as List<dynamic>)
      .map((e) => SevensPlayer.fromJson(e as Map<String, dynamic>))
      .toList(),
  seats: (json['seats'] as List<dynamic>).map((e) => e as String).toList(),
  currentPlayerId: json['currentPlayerId'] as String,
  starterId: json['starterId'] as String,
  tableCards:
      (json['tableCards'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  lastPlayedCard: json['lastPlayedCard'] as String? ?? '',
  lastPlayedById: json['lastPlayedById'] as String? ?? '',
  winner: json['winner'] as String?,
  restartRequesters:
      (json['restartRequesters'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
);

Map<String, dynamic> _$SevensStateToJson(SevensState instance) =>
    <String, dynamic>{
      'participants': instance.participants.map((e) => e.toJson()).toList(),
      'seats': instance.seats,
      'currentPlayerId': instance.currentPlayerId,
      'starterId': instance.starterId,
      'tableCards': instance.tableCards,
      'lastPlayedCard': instance.lastPlayedCard,
      'lastPlayedById': instance.lastPlayedById,
      'winner': instance.winner,
      'restartRequesters': instance.restartRequesters,
    };

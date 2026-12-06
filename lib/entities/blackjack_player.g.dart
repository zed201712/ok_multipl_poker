// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'blackjack_player.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

BlackjackPlayer _$BlackjackPlayerFromJson(Map<String, dynamic> json) =>
    BlackjackPlayer(
      uid: json['uid'] as String,
      name: json['name'] as String,
      cards: (json['cards'] as List<dynamic>).map((e) => e as String).toList(),
      avatarNumber: (json['avatarNumber'] as num?)?.toInt() ?? 0,
      isBot: json['isBot'] as bool? ?? false,
      stood: json['stood'] as bool? ?? false,
      decision: json['decision'] as String? ?? '',
      score: (json['score'] as num?)?.toInt() ?? 0,
    );

Map<String, dynamic> _$BlackjackPlayerToJson(BlackjackPlayer instance) =>
    <String, dynamic>{
      'uid': instance.uid,
      'name': instance.name,
      'avatarNumber': instance.avatarNumber,
      'isBot': instance.isBot,
      'cards': instance.cards,
      'stood': instance.stood,
      'decision': instance.decision,
      'score': instance.score,
    };

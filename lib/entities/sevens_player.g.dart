// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'sevens_player.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

SevensPlayer _$SevensPlayerFromJson(Map<String, dynamic> json) => SevensPlayer(
  uid: json['uid'] as String,
  name: json['name'] as String,
  cards: (json['cards'] as List<dynamic>).map((e) => e as String).toList(),
  coveredCards:
      (json['coveredCards'] as List<dynamic>?)
          ?.map((e) => e as String)
          .toList() ??
      const [],
  lastActionWasCover: json['lastActionWasCover'] as bool? ?? false,
  isBot: json['isBot'] as bool? ?? false,
  avatarNumber: (json['avatarNumber'] as num?)?.toInt() ?? 0,
);

Map<String, dynamic> _$SevensPlayerToJson(SevensPlayer instance) =>
    <String, dynamic>{
      'uid': instance.uid,
      'name': instance.name,
      'cards': instance.cards,
      'coveredCards': instance.coveredCards,
      'lastActionWasCover': instance.lastActionWasCover,
      'isBot': instance.isBot,
      'avatarNumber': instance.avatarNumber,
    };

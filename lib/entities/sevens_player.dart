import 'package:json_annotation/json_annotation.dart';

part 'sevens_player.g.dart';

/// 接龍的玩家資料，欄位意義見 docs/specs/sevens-rules.md「SevensPlayer 欄位」。
@JsonSerializable()
class SevensPlayer {
  final String uid;
  final String name;
  final List<String> cards;
  final List<String> coveredCards;
  final bool lastActionWasCover;
  final bool isBot;
  final int avatarNumber;

  SevensPlayer({
    required this.uid,
    required this.name,
    required this.cards,
    this.coveredCards = const [],
    this.lastActionWasCover = false,
    this.isBot = false,
    this.avatarNumber = 0,
  });

  factory SevensPlayer.fromJson(Map<String, dynamic> json) =>
      _$SevensPlayerFromJson(json);

  Map<String, dynamic> toJson() => _$SevensPlayerToJson(this);

  SevensPlayer copyWith({
    String? uid,
    String? name,
    List<String>? cards,
    List<String>? coveredCards,
    bool? lastActionWasCover,
    bool? isBot,
    int? avatarNumber,
  }) {
    return SevensPlayer(
      uid: uid ?? this.uid,
      name: name ?? this.name,
      cards: cards ?? this.cards,
      coveredCards: coveredCards ?? this.coveredCards,
      lastActionWasCover: lastActionWasCover ?? this.lastActionWasCover,
      isBot: isBot ?? this.isBot,
      avatarNumber: avatarNumber ?? this.avatarNumber,
    );
  }
}

import 'package:json_annotation/json_annotation.dart';

part 'blackjack_player.g.dart';

/// 21 點的玩家資料，欄位意義見 docs/specs/blackjack-rules.md「BlackjackPlayer 欄位」。
@JsonSerializable()
class BlackjackPlayer {
  final String uid;
  final String name;
  final int avatarNumber;
  final bool isBot;
  final List<String> cards;
  final bool stood;
  final String decision;
  final int score;

  BlackjackPlayer({
    required this.uid,
    required this.name,
    required this.cards,
    this.avatarNumber = 0,
    this.isBot = false,
    this.stood = false,
    this.decision = '',
    this.score = 0,
  });

  factory BlackjackPlayer.fromJson(Map<String, dynamic> json) => _$BlackjackPlayerFromJson(json);

  Map<String, dynamic> toJson() => _$BlackjackPlayerToJson(this);

  BlackjackPlayer copyWith({
    List<String>? cards,
    bool? stood,
    String? decision,
    int? score,
  }) {
    return BlackjackPlayer(
      uid: uid,
      name: name,
      avatarNumber: avatarNumber,
      isBot: isBot,
      cards: cards ?? this.cards,
      stood: stood ?? this.stood,
      decision: decision ?? this.decision,
      score: score ?? this.score,
    );
  }
}

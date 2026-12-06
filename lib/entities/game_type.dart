import 'package:collection/collection.dart';

/// 房間的遊戲種類，存在房間文件的 `gameType`，見 docs/specs/room.md「遊戲種類」。
enum GameType {
  bigTwo('big_two', 4),
  poker99('poker_99', 6),
  sevens('sevens', 4),
  blackjack('blackjack', 6);

  const GameType(this.id, this.maxPlayers);

  final String id;
  final int maxPlayers;

  static GameType? fromId(String? id) => values.firstWhereOrNull((t) => t.id == id);
}

import '../entities/game_type.dart';
import '../entities/participant_info.dart';
import '../entities/room.dart';

/// 配對的兩個判斷，不碰 Firestore：「我該待哪間」與房主判斷加入。
/// 規則見 docs/specs/room.md「配對：我該待哪間」「房間請求」。

/// 房間多久沒更新就當作不存在。
const aliveTime = Duration(seconds: 30);

bool isAlive(Room room, DateTime now) =>
    room.updatedAt == null || now.difference(room.updatedAt!.toDate()) <= aliveTime;

/// 大於 0 表示 [a] 排序比 [b] 高：指定遊戲房 > 快速配對房，再比人數，再比房號。
int compareRank(Room a, Room b) {
  if (a.quickMatch != b.quickMatch) return a.quickMatch ? -1 : 1;
  if (a.participants.length != b.participants.length) {
    return a.participants.length - b.participants.length;
  }
  return a.roomId.compareTo(b.roomId);
}

class RoomDecision {
  /// 待在這間（我已在名單裡）；送加入時是核准前暫時待的原房。
  final String? stay;

  /// 送加入請求給這間。
  final Room? join;

  /// 自己開一間。
  final bool create;

  /// 要離開的房。
  final List<String> leave;

  /// 我想玩的遊戲；快速配對而且還沒進指定房時為 null。加入請求與開房都用它。
  final GameType? game;

  const RoomDecision({this.stay, this.join, this.create = false, this.leave = const [], this.game});
}

bool _contains(Room room, String uid) => room.participants.any((p) => p.id == uid);

/// 想玩 [game]（null 是任何遊戲）時能不能接受 [room]。
bool _accepts(Room room, GameType? game, String uid) {
  if (game == null) return true;
  if (room.quickMatch) return !_contains(room, uid);
  return room.gameType == game.id;
}

/// 加入 [room] 時的人數上限：要改遊戲的快速房用 [game] 的上限。
int _capacity(Room room, GameType? game) => game != null && room.quickMatch ? game.maxPlayers : room.maxPlayers;

RoomDecision decideRoom({
  required String uid,
  required GameType? wish,
  required List<Room> openRooms,
  required DateTime now,
  Set<String> skipped = const {},
}) {
  final rooms = openRooms
      .where((r) => r.state == 'open' && GameType.fromId(r.gameType) != null && isAlive(r, now))
      .toList();
  final mine = rooms.where((r) => _contains(r, uid)).toList();

  // 已經在一間能接受的指定房裡，就變成那款遊戲的玩家
  final locked = mine.where((r) => !r.quickMatch && _accepts(r, wish, uid)).maxOrNull(compareRank);
  final game = locked != null ? GameType.fromId(locked.gameType) : wish;

  final candidates = rooms.where((r) {
    if (!_accepts(r, game, uid)) return false;
    if (_contains(r, uid)) return true;
    return !skipped.contains(r.roomId) && r.participants.length < _capacity(r, game);
  });
  final target = candidates.maxOrNull(compareRank);

  if (target == null) {
    return RoomDecision(create: true, leave: [for (final r in mine) r.roomId], game: game);
  }
  if (_contains(target, uid)) {
    return RoomDecision(
      stay: target.roomId,
      leave: [for (final r in mine) if (r.roomId != target.roomId) r.roomId],
      game: game,
    );
  }
  final kept = mine.where((r) => _accepts(r, game, uid)).toList();
  return RoomDecision(
    stay: kept.maxOrNull(compareRank)?.roomId,
    join: target,
    leave: [for (final r in mine) if (!kept.contains(r)) r.roomId],
    game: game,
  );
}

/// 房主判斷 [player] 想玩 [game]（null 是任何遊戲）時能不能加入 [room]。
/// 回傳加入後的房間；已在名單裡回傳原本的 [room]；拒絕回傳 null。
Room? admitJoin(Room room, ParticipantInfo player, GameType? game) {
  if (_contains(room, player.id)) return room;
  if (room.state != 'open') return null;

  var admitted = room;
  if (game != null && room.quickMatch) {
    admitted = room.copyWith(gameType: game.id, quickMatch: false, maxPlayers: game.maxPlayers);
  } else if (game != null && game.id != room.gameType) {
    return null;
  }
  if (admitted.participants.length >= admitted.maxPlayers) return null;

  final participants = [...admitted.participants, player];
  return admitted.copyWith(
    participants: participants,
    state: participants.length == admitted.maxPlayers ? 'playing' : 'open',
  );
}

extension<T> on Iterable<T> {
  T? maxOrNull(int Function(T a, T b) compare) => isEmpty ? null : reduce((a, b) => compare(a, b) >= 0 ? a : b);
}

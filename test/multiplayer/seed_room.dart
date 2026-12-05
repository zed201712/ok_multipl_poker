import 'package:cloud_firestore/cloud_firestore.dart';

/// 寫入一間房間文件：配對在等待畫面完成，遊戲控制器拿到的是已開打（playing）的房，
/// 見 docs/specs/room.md「進入點」。第一位玩家是建立者與房主。
Future<void> seedRoom(
  FirebaseFirestore store,
  String roomId,
  List<String> players, {
  String gameType = 'big_two',
  String state = 'playing',
  bool randomizeSeats = false,
}) =>
    store.collection('rooms').doc(roomId).set({
      'creatorUid': players.first,
      'managerUid': players.first,
      'title': 'Turn Based Game',
      'maxPlayers': players.length,
      'state': state,
      'body': '',
      'matchMode': 'turn_based',
      'visibility': 'public',
      'randomizeSeats': randomizeSeats,
      'gameType': gameType,
      'quickMatch': false,
      'participants': [for (final p in players) {'id': p, 'name': p, 'avatarNumber': 1}],
      'seats': players,
      'createdAt': Timestamp.now(),
      'updatedAt': Timestamp.now(),
    });

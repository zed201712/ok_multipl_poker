import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_room_state_controller.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

/// 多人配對情境，見 docs/specs/room.md「配對：我該待哪間」「房間請求」。
/// 撞在一起的時刻模擬不了，所以先寫入「撞完」的房間，再啟動各自的控制器。
void main() {
  late FakeFirebaseFirestore store;
  final controllers = <FirestoreRoomStateController>[];

  setUp(() => store = FakeFirebaseFirestore());
  tearDown(() {
    for (final c in controllers) {
      c.dispose();
    }
    controllers.clear();
  });

  FirestoreRoomStateController player(String uid, {Duration joinTimeout = const Duration(milliseconds: 300)}) {
    final c = FirestoreRoomStateController(
      store,
      MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
      SettingsController(store: MemoryOnlySettingsPersistence()),
      tick: const Duration(milliseconds: 50),
      joinTimeout: joinTimeout,
    );
    controllers.add(c);
    return c;
  }

  CollectionReference<Map<String, dynamic>> rooms() => store.collection('rooms');

  Future<void> seedRoom(String id, List<String> players, {GameType game = GameType.bigTwo, bool quick = false}) =>
      rooms().doc(id).set({
        'creatorUid': players.first,
        'managerUid': players.first,
        'title': 'Turn Based Game',
        'maxPlayers': game.maxPlayers,
        'state': 'open',
        'body': '',
        'matchMode': 'turn_based',
        'visibility': 'public',
        'randomizeSeats': true,
        'gameType': game.id,
        'quickMatch': quick,
        'participants': [for (final p in players) {'id': p, 'name': p, 'avatarNumber': 1}],
        'seats': players,
        'createdAt': Timestamp.now(),
        'updatedAt': Timestamp.now(),
      });

  Future<List<Room>> allRooms() async => (await rooms().get()).docs.map(Room.fromFirestore).toList();

  List<String> idsOf(Room r) => r.participants.map((p) => p.id).toList();

  Future<void> waitUntil(Future<bool> Function() condition, String reason) async {
    final end = DateTime.now().add(const Duration(seconds: 5));
    while (!await condition()) {
      if (DateTime.now().isAfter(end)) fail('等不到：$reason；目前的房間：${(await allRooms()).map((r) => '${r.roomId}${idsOf(r)}${r.state}')}');
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  }

  test('第一個人開房，第二個人加入同一間', () async {
    player('u1').startMatching(GameType.bigTwo);
    await waitUntil(() async => (await allRooms()).length == 1, '第一個人開房');
    player('u2').startMatching(GameType.bigTwo);
    await waitUntil(() async {
      final all = await allRooms();
      return all.length == 1 && idsOf(all.single).toSet().containsAll(['u1', 'u2']);
    }, '兩人在同一間');
    final r = (await allRooms()).single;
    expect(r.gameType, 'big_two');
    expect(r.quickMatch, isFalse);
    expect(r.maxPlayers, 4);
  });

  test('快速配對沒有房 → 開快速房，遊戲是「遊戲種類」之一', () async {
    player('u1').startMatching(null);
    await waitUntil(() async => (await allRooms()).length == 1, '開房');
    final r = (await allRooms()).single;
    expect(r.quickMatch, isTrue);
    expect(GameType.fromId(r.gameType), isNotNull);
  });

  test('快速配對隨機挑到最後一款時開 21 點快速房，最多 6 人', () async {
    final c = FirestoreRoomStateController(
      store,
      MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
      SettingsController(store: MemoryOnlySettingsPersistence()),
      tick: const Duration(milliseconds: 50),
      random: _LastRandom(),
    );
    controllers.add(c);
    c.startMatching(null);
    await waitUntil(() async => (await allRooms()).length == 1, '開房');
    final r = (await allRooms()).single;
    expect(r.gameType, 'blackjack');
    expect(r.maxPlayers, 6);
  });

  test('ex2：兩間單人快速房 → 房號小的人搬過去，房號小的房刪除', () async {
    await seedRoom('room_a', ['u1'], quick: true);
    await seedRoom('room_b', ['u2'], quick: true);
    player('u1').startMatching(null);
    player('u2').startMatching(null);
    await waitUntil(() async {
      final all = await allRooms();
      return all.length == 1 && all.single.roomId == 'room_b' && idsOf(all.single).length == 2;
    }, '合成 room_b');
  });

  test('ex3：快速房 1 人＋大老二房 1 人 → 快速房的人搬，即使快速房房號大', () async {
    await seedRoom('room_z', ['u1'], quick: true);
    await seedRoom('room_a', ['u2']);
    player('u1').startMatching(null);
    player('u2').startMatching(GameType.bigTwo);
    await waitUntil(() async {
      final all = await allRooms();
      return all.length == 1 && all.single.roomId == 'room_a' && idsOf(all.single).length == 2;
    }, '合成 room_a');
  });

  test('決定 1：快速房 2 人，第三人按大老二 → 加入並把房間改成大老二', () async {
    await seedRoom('q', ['u1', 'u2'], game: GameType.poker99, quick: true);
    player('u1').startMatching(null);
    player('u2').startMatching(null);
    player('u3').startMatching(GameType.bigTwo);
    await waitUntil(() async {
      final all = await allRooms();
      return all.length == 1 && idsOf(all.single).length == 3;
    }, '三人在 q');
    final r = (await allRooms()).single;
    expect(r.gameType, 'big_two');
    expect(r.quickMatch, isFalse);
    expect(r.maxPlayers, 4);
  });

  test('決定 2：99 快速房 5 人＋大老二房 1 人 → 3 人搬過去湊滿開打，2 人留在快速房', () async {
    await seedRoom('b', ['u0']);
    await seedRoom('q', ['u1', 'u2', 'u3', 'u4', 'u5'], game: GameType.poker99, quick: true);
    player('u0').startMatching(GameType.bigTwo);
    for (final u in ['u1', 'u2', 'u3', 'u4', 'u5']) {
      player(u).startMatching(null);
    }
    await waitUntil(() async {
      final all = {for (final r in await allRooms()) r.roomId: r};
      final b = all['b'], q = all['q'];
      return b != null && q != null && b.state == 'playing' && idsOf(b).length == 4 && idsOf(q).length == 2;
    }, 'b 開打、q 剩 2 人');
    final q = (await rooms().doc('q').get());
    expect(Room.fromFirestore(q).state, 'open');
  });

  test('房主依序處理：加入在前、開始在後 → 那個人在牌局裡', () async {
    await seedRoom('r', ['u1']);
    await rooms().doc('r').collection('requests').doc('q1').set({
      'requestId': 'q1', 'roomId': 'r', 'participantId': 'u2', 'managerUid': 'u1',
      'body': {'action': 'join', 'name': 'u2', 'avatarNumber': 1, 'game': 'big_two'},
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(1000),
    });
    await rooms().doc('r').collection('requests').doc('q2').set({
      'requestId': 'q2', 'roomId': 'r', 'participantId': 'u3', 'managerUid': 'u1',
      'body': {'action': 'start_game'},
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(2000),
    });
    player('u1').startMatching(GameType.bigTwo);
    await waitUntil(() async => Room.fromFirestore(await rooms().doc('r').get()).state == 'playing', '開打');
    expect(idsOf(Room.fromFirestore(await rooms().doc('r').get())), ['u1', 'u2']);
  });

  test('房主依序處理：開始在前、加入在後 → 加入被拒', () async {
    await seedRoom('r', ['u1']);
    await rooms().doc('r').collection('requests').doc('q1').set({
      'requestId': 'q1', 'roomId': 'r', 'participantId': 'u3', 'managerUid': 'u1',
      'body': {'action': 'start_game'},
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(1000),
    });
    await rooms().doc('r').collection('requests').doc('q2').set({
      'requestId': 'q2', 'roomId': 'r', 'participantId': 'u2', 'managerUid': 'u1',
      'body': {'action': 'join', 'name': 'u2', 'avatarNumber': 1, 'game': 'big_two'},
      'createdAt': Timestamp.fromMillisecondsSinceEpoch(2000),
    });
    player('u1').startMatching(GameType.bigTwo);
    await waitUntil(() async => (await rooms().doc('r').collection('requests').get()).docs.isEmpty, '請求都處理完');
    final r = Room.fromFirestore(await rooms().doc('r').get());
    expect(r.state, 'playing');
    expect(idsOf(r), ['u1']);
  });

  test('目標房的房主沒有回應 → 逾時後送離開，改自己開房', () async {
    await seedRoom('dead', ['ghost']);
    player('u1').startMatching(GameType.bigTwo);
    await waitUntil(() async {
      final all = await allRooms();
      return all.any((r) => r.roomId != 'dead' && idsOf(r).contains('u1'));
    }, 'u1 自己開房');
    final requests = (await rooms().doc('dead').collection('requests').get()).docs.map((d) => d.data()).toList();
    expect(requests.map((r) => (r['body'] as Map)['action']), containsAll(['join', 'leave']));
  });

  test('加入請求還沒有答案、自己的房先開打 → 送離開給那間', () async {
    await seedRoom('low', ['u1', 'ghost9']);
    await seedRoom('zz_high', ['ghost1', 'ghost2']);
    final u1 = player('u1', joinTimeout: const Duration(seconds: 30)); // 不讓逾時先送出離開
    u1.startMatching(GameType.bigTwo);
    Future<List<String>> highActions() async => (await rooms().doc('zz_high').collection('requests').get())
        .docs
        .map((d) => (d.data()['body'] as Map)['action'] as String)
        .toList();
    await waitUntil(() async => (await highActions()).contains('join'), '送出加入');
    await waitUntil(() async => u1.roomStateStream.value?.room?.roomId == 'low', '待在 low');
    await u1.requestStart();
    await waitUntil(() async => (await highActions()).contains('leave'), '放棄加入時送離開');
    expect(Room.fromFirestore(await rooms().doc('low').get()).state, 'playing');
  });

  test('leaveMatching：只有自己的房刪除', () async {
    final u1 = player('u1');
    u1.startMatching(GameType.sevens);
    await waitUntil(() async => u1.roomStateStream.value?.room != null, '進房');
    await u1.leaveMatching();
    await waitUntil(() async => (await allRooms()).isEmpty, '房間刪除');
  });
}

/// 每次都挑最後一個選項，讓快速配對挑到「遊戲種類」表的最後一款。
class _LastRandom implements Random {
  @override
  int nextInt(int max) => max - 1;
  @override
  bool nextBool() => false;
  @override
  double nextDouble() => 0;
}

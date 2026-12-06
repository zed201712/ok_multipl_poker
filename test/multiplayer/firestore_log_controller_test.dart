import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/firestore_log/firestore_log.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_room_state_controller.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import 'seed_room.dart';

/// docs/specs/firestore-log.md「記錄什麼」
void main() {
  late FakeFirebaseFirestore firestore;
  late FirestoreRoomStateController controller;
  late FirestoreLog log;

  setUp(() {
    firestore = FakeFirebaseFirestore();
    controller = FirestoreRoomStateController(
      firestore,
      MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1')),
      SettingsController(store: MemoryOnlySettingsPersistence()),
    );
    log = FirestoreLog();
  });

  tearDown(() {
    controller.dispose();
    log.dispose();
  });

  Future<void> settle() => Future<void>.delayed(const Duration(milliseconds: 100));

  test('進房後記錄房間文件、requests、responses 的快照', () async {
    await seedRoom(firestore, 'r1', ['u1', 'u2']);
    controller.setRoomId('r1');
    await settle();

    final room = log.entries.map((r) => r.object).whereType<FirestoreSnapshotLog>();
    expect(room.map((s) => '[${s.tag}] ${s.path}'),
        containsAll(['[room] rooms/r1', '[requests] rooms/r1/requests', '[responses] rooms/r1/responses']));
    expect((room.firstWhere((s) => s.tag == 'room').data as Map)['state'], 'playing', reason: '存完整的原始資料');
  });

  test('非房主送出請求記一筆 [send]', () async {
    await seedRoom(firestore, 'r1', ['u2', 'u1']); // 房主是 u2
    controller.setRoomId('r1');
    await settle();
    await controller.sendRequest(roomId: 'r1', body: {'action': 'game_action', 'name': 'hit', 'payload': {}});
    await settle();
    expect(log.entries.map((r) => r.message), contains('[send] rooms/r1 action=game_action name=hit payload={}'));
  });

  test('房主的本地請求也記 [send]，最後加 local', () async {
    await seedRoom(firestore, 'r1', ['u1', 'u2']); // 房主是 u1
    controller.setRoomId('r1');
    await settle();
    await controller.sendRequest(roomId: 'r1', body: {'action': 'game_action', 'name': 'stand', 'payload': {}});
    await settle();
    expect(log.entries.map((r) => r.message), contains('[send] rooms/r1 action=game_action name=stand payload={} local'));
  });

  test('配對時記錄等待中的房間，以文件 id 分組', () async {
    await seedRoom(firestore, 'r2', ['u2'], state: 'open');
    controller.startMatching(GameType.bigTwo);
    await settle();

    final lobby = log.entries.map((r) => r.object).whereType<FirestoreSnapshotLog>().firstWhere((s) => s.tag == 'lobby');
    expect((lobby.data as Map).keys, ['r2']);
  });
}

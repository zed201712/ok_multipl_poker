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

    final messages = log.entries.map((r) => r.message).toList();
    expect(messages, contains(startsWith('[room] rooms/r1 fromCache=false pendingWrites=false\n{')));
    expect(messages.firstWhere((m) => m.startsWith('[room]')), contains('"state":"playing"'));
    expect(messages, contains(startsWith('[requests] rooms/r1/requests ')));
    expect(messages, contains(startsWith('[responses] rooms/r1/responses ')));
  });

  test('配對時記錄等待中的房間，以文件 id 分組', () async {
    await seedRoom(firestore, 'r2', ['u2'], state: 'open');
    controller.startMatching(GameType.bigTwo);
    await settle();

    final lobby = log.entries.map((r) => r.message).firstWhere((m) => m.startsWith('[lobby]'));
    expect(lobby, contains('{"r2":{'));
  });
}

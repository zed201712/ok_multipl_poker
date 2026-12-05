import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import 'seed_room.dart';

/// 連線除錯視窗的資料來源（docs/specs/debug-connection.md「視窗內容」）。
void main() {
  test('進房後快照帶出集合、房間、房主與解開的遊戲狀態', () async {
    final store = FakeFirebaseFirestore();
    final controller = FirestoreTurnBasedGameController<SevensState>(
      store: store,
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'host')),
      delegate: SevensDelegate(random: Random(1)),
      settingsController: SettingsController(store: MemoryOnlySettingsPersistence()),
    );
    addTearDown(controller.dispose);

    const roomId = 'r1';
    await seedRoom(store, roomId, ['host', 'guest'], gameType: 'sevens');
    controller.setRoomId(roomId);

    final snapshot = await controller.connectionSnapshotStream.firstWhere(
      (ConnectionSnapshot s) => s.sections['遊戲狀態']!['gameStatus'] == 'playing',
    );
    expect(snapshot.sections['連線'], {'uid': 'host', '集合': 'rooms', '房間': roomId, '房主': '是'});
    expect(snapshot.sections['房間文件']!['managerUid'], 'host');
    expect(snapshot.sections['房間文件']!['gameType'], 'sevens');
    expect(snapshot.sections['等待中的房間'], isEmpty, reason: '遊戲桌不訂閱等待中的房間');
  });
}

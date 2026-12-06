import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_room_state_controller.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

/// 配對開的房間，遊戲種類與人數上限由遊戲決定（見 docs/specs/room.md「遊戲種類」）。
void main() {
  for (final (game, id, max) in [
    (GameType.bigTwo, 'big_two', 4),
    (GameType.poker99, 'poker_99', 6),
    (GameType.sevens, 'sevens', 4),
    (GameType.blackjack, 'blackjack', 6),
  ]) {
    test('$id 配對開房：gameType = $id，最多 $max 人', () async {
      final store = FakeFirebaseFirestore();
      final controller = FirestoreRoomStateController(
        store,
        MockFirebaseAuth(signedIn: true),
        SettingsController(store: MemoryOnlySettingsPersistence()),
      );
      addTearDown(controller.dispose);

      controller.startMatching(game);
      final doc = await store.collection('rooms').snapshots().firstWhere((s) => s.docs.isNotEmpty);

      expect(doc.docs.single.data()['gameType'], id);
      expect(doc.docs.single.data()['maxPlayers'], max);
      expect(doc.docs.single.data()['quickMatch'], isFalse);
    });
  }
}

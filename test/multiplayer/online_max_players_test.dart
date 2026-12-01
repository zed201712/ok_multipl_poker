import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/game_internals/big_two_delegate.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_big_two_controller.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_poker_99_controller.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

/// 線上配對建立的房間，人數上限由遊戲決定（見 docs/specs/room.md）。
void main() {
  late FakeFirebaseFirestore store;
  late MockFirebaseAuth auth;
  late SettingsController settings;

  setUp(() {
    store = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(signedIn: true);
    settings = SettingsController(store: MemoryOnlySettingsPersistence());
  });

  Future<int> maxPlayersOf(String collection, String? roomId) async {
    expect(roomId, isNotNull);
    final doc = await store.collection(collection).doc(roomId).get();
    return doc.data()!['maxPlayers'] as int;
  }

  test('大老二線上配對最多 4 人', () async {
    final controller = FirestoreBigTwoController(
      firestore: store,
      auth: auth,
      settingsController: settings,
      delegate: BigTwoDelegate(),
    );

    final roomId = await controller.matchRoom();

    expect(await maxPlayersOf('big_two_rooms', roomId), 4);
  });

  test('Poker 99 線上配對最多 6 人', () async {
    final controller = FirestorePoker99Controller(
      firestore: store,
      auth: auth,
      settingsController: settings,
      delegate: Poker99Delegate(),
    );

    final roomId = await controller.matchRoom();

    expect(await maxPlayersOf('poker_99_rooms', roomId), 6);
  });
}

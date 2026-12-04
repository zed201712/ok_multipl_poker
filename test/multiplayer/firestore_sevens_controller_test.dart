import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_sevens_controller.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/sevens_ai/sevens_ai.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

/// 接龍控制器：補位 bot 由誰驅動（docs/specs/sevens-rules.md「控制器」）、applyActionAs（turn-based-sync.md「對外介面」）。
/// 對應分鏡 explain/images/接龍/接龍-測試.png 的 T8。Firebase 用 FakeFirebaseFirestore 與 MockFirebaseAuth。
void main() {
  late FakeFirebaseFirestore store;

  setUp(() {
    store = FakeFirebaseFirestore();
  });

  SettingsController newSettings() => SettingsController(store: MemoryOnlySettingsPersistence());

  Future<void> waitUntil(bool Function() done, String what) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) throw TestFailure('等不到：$what');
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }

  group('applyActionAs', () {
    late FirestoreTurnBasedGameController<SevensState> host;
    late FirestoreTurnBasedGameController<SevensState> guest;

    FirestoreTurnBasedGameController<SevensState> newController(MockFirebaseAuth auth) =>
        FirestoreTurnBasedGameController<SevensState>(
          store: store,
          auth: auth,
          delegate: SevensDelegate(random: Random(1)),
          collectionName: 'sevens_rooms',
          settingsController: newSettings(),
        );

    setUp(() async {
      host = newController(MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'host')));
      guest = newController(MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'guest')));
      await host.matchAndJoinRoom(maxPlayers: 4, randomizeSeats: false);
      await guest.matchAndJoinRoom(maxPlayers: 4);
      await waitUntil(() => host.roomStateController.roomStateStream.value?.room?.participants.length == 2, '兩人進房');
      await host.startGame();
      await waitUntil(() => guest.gameStateStream.value?.gameStatus == GameStatus.playing, '開局');
    });

    tearDown(() {
      host.dispose();
      guest.dispose();
    });

    test('房主以先手的身分出♠7：雙方都看到上桌', () async {
      final starter = host.getCustomGameState()!.starterId;
      host.applyActionAs(starter, 'play_card', {'card': 'S7'});
      await waitUntil(() => guest.getCustomGameState()?.tableCards.contains('S7') ?? false, '♠7 上桌');
      expect(host.getCustomGameState()!.lastPlayedById, starter);
      expect(host.gameStateStream.value!.currentPlayerId, isNot(starter));
    });

    test('不是房主時不做事', () async {
      final starter = guest.getCustomGameState()!.starterId;
      guest.applyActionAs(starter, 'play_card', {'card': 'S7'});
      await Future<void>.delayed(const Duration(milliseconds: 200));
      expect(host.getCustomGameState()!.tableCards, isEmpty);
      expect(guest.getCustomGameState()!.tableCards, isEmpty);
    });
  });

  group('FirestoreSevensController', () {
    /// 每個控制器的 gameStateStream 最新推上來的狀態。
    final latestOf = <FirestoreSevensController, TurnBasedGameState<SevensState>?>{};

    FirestoreSevensController newController(String uid, int seed) {
      final c = FirestoreSevensController(
        firestore: store,
        auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
        settingsController: newSettings(),
        delegate: SevensDelegate(random: Random(seed)),
      );
      c.gameStateStream.listen((g) => latestOf[c] = g);
      return c;
    }

    /// 輪到 [uid] 時用電腦玩家的策略替他出牌或蓋牌，送出後等手牌少一張。
    Future<void> takeTurn(FirestoreSevensController c, String uid) async {
      final state = c.getCustomGameState()!;
      final me = state.participants.firstWhere((p) => p.uid == uid);
      final ai = SevensAI(aiUserId: uid, delegate: SevensDelegate(), onAction: (_) {});
      final play = ai.choosePlay(state, me.cards);
      if (play != null) {
        await c.playCard(play);
      } else {
        await c.coverCard(ai.chooseCover(state, me));
      }
      await waitUntil(
        () => c.getCustomGameState()!.participants.firstWhere((p) => p.uid == uid).cards.length == me.cards.length - 1,
        '$uid 的動作生效',
      );
    }

    /// 真人輪到時由各自的控制器出牌，bot 輪到時不碰，直到牌局結束。
    Future<TurnBasedGameState<SevensState>> playToEnd(Map<String, FirestoreSevensController> humans) async {
      final watcher = humans.values.first;
      while (true) {
        await waitUntil(() {
          final g = latestOf[watcher];
          return g?.gameStatus == GameStatus.finished ||
              (g?.gameStatus == GameStatus.playing && humans.containsKey(g!.customState.currentPlayerId));
        }, '輪到真人或牌局結束（bot 要自己動）');
        final g = latestOf[watcher]!;
        if (g.gameStatus == GameStatus.finished) return g;
        final uid = g.customState.currentPlayerId;
        await takeTurn(humans[uid]!, uid);
      }
    }

    test('線上配對最多 4 人，collection 為 sevens_rooms', () async {
      final c = newController('me', 1);
      final roomId = await c.matchRoom();
      final doc = await store.collection('sevens_rooms').doc(roomId).get();
      expect(doc.data()!['maxPlayers'], 4);
      c.dispose();
    });

    test('單機：補 3 個 bot，bot 自動出牌或蓋牌，打到結束', () async {
      final c = newController('me', 2);
      await c.matchRoom();
      await waitUntil(() => latestOf[c]?.gameStatus == GameStatus.matching, '配對後等待中');
      await c.startGame();
      await waitUntil(() => latestOf[c]?.gameStatus == GameStatus.playing, '單機開局');
      expect(c.getCustomGameState()!.seats, unorderedEquals(['me', 'bot_1', 'bot_2', 'bot_3']));

      final end = await playToEnd({'me': c});
      expect(end.customState.participants.every((p) => p.cards.isEmpty), isTrue);
      expect(end.customState.winner, SevensDelegate().ranking(end.customState).first);
      c.dispose();
    }, timeout: const Timeout(Duration(minutes: 1)));

    test('線上 2 人：補 2 個 bot，由房主替 bot 出牌，打到結束', () async {
      final host = newController('host', 3);
      final guest = newController('guest', 4);
      await host.matchRoom();
      await guest.matchRoom();
      await waitUntil(() => host.participantCount() == 2, '兩人進房');
      await host.startGame();
      await waitUntil(() => latestOf[guest]?.gameStatus == GameStatus.playing, '線上開局');
      expect(guest.getCustomGameState()!.seats, unorderedEquals(['host', 'guest', 'bot_1', 'bot_2']));

      final end = await playToEnd({'host': host, 'guest': guest});
      expect(end.customState.participants.every((p) => p.cards.isEmpty), isTrue);
      host.dispose();
      guest.dispose();
    }, timeout: const Timeout(Duration(minutes: 1)));
  });
}

import 'dart:convert';
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_blackjack_controller.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import 'seed_room.dart';

/// 21 點控制器：單機補 1 個電腦玩家、線上不補、同時決定、重開
/// （docs/specs/blackjack-rules.md「控制器」、docs/specs/bot-mode.md）。
/// Firebase 用 FakeFirebaseFirestore 與 MockFirebaseAuth。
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

  /// 每個控制器的 gameStateStream 最新推上來的狀態。
  final latestOf = <FirestoreBlackjackController, TurnBasedGameState<BlackjackState>?>{};

  FirestoreBlackjackController newController(String uid, int seed) {
    final c = FirestoreBlackjackController(
      firestore: store,
      auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
      settingsController: newSettings(),
      delegate: BlackjackDelegate(random: Random(seed)),
    );
    c.gameStateStream.listen((g) => latestOf[c] = g);
    return c;
  }

  String snapshot(BlackjackState s) => jsonEncode(s.toJson());

  /// 真人每一步都停牌，電腦玩家不碰，直到牌局結束。
  Future<TurnBasedGameState<BlackjackState>> standToEnd(Map<String, FirestoreBlackjackController> humans) async {
    final watcher = humans.values.first;
    while (true) {
      await waitUntil(() {
        final g = latestOf[watcher];
        return g?.gameStatus == GameStatus.finished ||
            (g?.customState.participants.any((p) => humans.containsKey(p.uid) && !p.stood && p.decision == '') ?? false);
      }, '有真人要決定或牌局結束（電腦玩家要自己動）');
      final g = latestOf[watcher]!;
      if (g.gameStatus == GameStatus.finished) return g;
      final uid = g.customState.participants.firstWhere((p) => humans.containsKey(p.uid) && !p.stood && p.decision == '').uid;
      final before = snapshot(g.customState);
      await humans[uid]!.stand();
      await waitUntil(() => snapshot(latestOf[watcher]!.customState) != before, '$uid 停牌生效');
    }
  }

  test('單機：補 1 個電腦玩家，它每一步自己決定；打完 5 回合後結束，自己請求就重開', () async {
    final c = newController('me', 2);
    await c.startGame(); // 遊戲桌沒帶房號 → 單機局
    await waitUntil(() => latestOf[c]?.gameStatus == GameStatus.playing, '單機開局');
    expect(c.getCustomGameState()!.seats, unorderedEquals(['me', 'bot_1']));

    final end = await standToEnd({'me': c});
    expect(end.customState.round, 5);
    expect(end.customState.winner, isNotNull);

    await c.restart();
    await waitUntil(() => c.getCustomGameState()!.round == 1 && c.getCustomGameState()!.winner == null, '單機重開');
    c.dispose();
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('單機：電腦玩家思考的 300 ms 內自己先要牌，兩個決定都保留', () async {
    final c = newController('me', 5);
    await c.startGame();
    await waitUntil(() => latestOf[c]?.gameStatus == GameStatus.playing, '單機開局');
    // 單機座位是隨機插入的，起手牌不固定：有人起手 21（直接停）就重開，直到兩人都要決定
    for (var i = 0; c.getCustomGameState()!.participants.any((p) => p.stood); i++) {
      expect(i, lessThan(20));
      await c.restart();
    }

    await c.hit(); // 電腦玩家還在等 300 ms
    expect(c.getCustomGameState()!.participants.firstWhere((p) => p.uid == 'me').decision, 'hit');

    await waitUntil(
      () => c.getCustomGameState()!.participants.firstWhere((p) => p.uid == 'me').cards.length == 3,
      '電腦玩家決定後一起生效，我的要牌沒被蓋掉',
    );
    c.dispose();
  });

  test('線上 2 人：不補電腦玩家；各自停牌打完 5 回合，雙方看到同一個結果；兩人都請求後重開', () async {
    final host = newController('host', 3);
    final guest = newController('guest', 4);
    await seedRoom(store, 'r', ['host', 'guest'], gameType: 'blackjack');
    host.joinRoom('r');
    guest.joinRoom('r');
    await waitUntil(() => latestOf[guest]?.gameStatus == GameStatus.playing, '線上開局');
    expect(guest.getCustomGameState()!.seats, ['host', 'guest']);

    final end = await standToEnd({'host': host, 'guest': guest});
    await waitUntil(() => latestOf[host]?.gameStatus == GameStatus.finished, '房主也看到結束');
    expect(latestOf[host]!.customState.winner, end.customState.winner);
    expect(
      latestOf[host]!.customState.participants.map((p) => p.score),
      end.customState.participants.map((p) => p.score),
    );

    await host.restart();
    await guest.restart();
    await waitUntil(() => latestOf[guest]?.customState.winner == null && latestOf[guest]!.customState.round == 1, '重開');
    host.dispose();
    guest.dispose();
  }, timeout: const Timeout(Duration(minutes: 1)));

  test('線上：非房主的一個請求只套用一次（房主已停牌時，要牌一次只拿一張）', () async {
    final host = newController('host', 3);
    final guest = newController('guest', 4);
    await seedRoom(store, 'r', ['host', 'guest'], gameType: 'blackjack');
    host.joinRoom('r');
    guest.joinRoom('r');
    await waitUntil(() => latestOf[guest]?.gameStatus == GameStatus.playing, '線上開局');

    BlackjackState stateOf(FirestoreBlackjackController c) => latestOf[c]!.customState;

    await host.stand();
    await waitUntil(() => stateOf(guest).participants.firstWhere((p) => p.uid == 'host').decision == 'stand', '房主停牌');

    // 房主已停牌，要牌一次就結算這一步：拿到第 3 張；爆了就直接進下一回合
    await guest.hit();
    await waitUntil(() {
      final s = stateOf(guest);
      return s.round > 1 || s.participants.firstWhere((p) => p.uid == 'guest').cards.length >= 3;
    }, '要牌生效');
    await Future<void>.delayed(const Duration(milliseconds: 300));

    final s = stateOf(guest);
    final guestNow = s.participants.firstWhere((p) => p.uid == 'guest');
    final round1Cards = s.round == 1 ? guestNow.cards : s.lastRound.firstWhere((r) => r.uid == 'guest').cards;
    expect(round1Cards, hasLength(3), reason: '要牌一次只拿一張');
    if (s.round > 1) expect(guestNow.decision, '', reason: '上一回合的動作不會帶進新回合');
    host.dispose();
    guest.dispose();
  });
}

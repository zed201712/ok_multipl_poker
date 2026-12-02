import 'dart:convert';
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/big_two_state.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/poker_99_play_payload.dart';
import 'package:ok_multipl_poker/entities/poker_99_state.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/room_state.dart';
import 'package:ok_multipl_poker/game_internals/big_two_delegate.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_action.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/BotContext.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import '../property/property_helpers.dart';

/// 單機（BotContext）vs 線上（FakeFirebaseFirestore）差異測試（AI測試原則.md §2）。
///
/// 同一個種子先用純 delegate 打出初始狀態與動作腳本，兩個後端各自從初始狀態的
/// 獨立副本重播；每一步單機的 gameStateStream 要等於線上每位玩家的 gameStateStream
/// （docs/specs/bot-mode.md「兩種模式的差異」）。
void main() {
  // 線上每一步都要經過 Firestore 往返，局數取在整個檔案約 20 秒內
  const bigTwoGames = 5;
  const poker99Games = 10;

  const user = 'user';

  group('大老二：單機 vs 線上', () {
    // 單機：使用者 + 3 個機器人；線上上限 4 人，滿員自動開局
    final players = [user, 'bot_1', 'bot_2', 'bot_3'];

    test('同一串動作，每一步兩種模式的狀態相同', () async {
      await forAllSeedsAsync(bigTwoGames, (seed, log) async {
        final (s0, script) = bigTwoScript(Random(seed), players, log);
        final single = await SingleBackend.start<BigTwoState>(
          userId: user,
          botIds: players.skip(1).toList(),
          delegate: _FixedStartBigTwo(s0),
          initialCustomState: BigTwoState(participants: [], seats: [], currentPlayerId: ''),
        );
        final online = await OnlineBackend.start<BigTwoState>(
          playerIds: players,
          maxPlayers: 4,
          newDelegate: () => _FixedStartBigTwo(s0),
        );
        await replayAndCompare(single, online, script, log);
      });
    });
  });

  group('Poker 99：單機 vs 線上', () {
    // 單機：使用者 + 2 個機器人；線上上限 6 人，3 人時由房主送 start_game
    final players = [user, 'bot_1', 'bot_2'];

    test('同一串動作，每一步兩種模式的狀態相同', () async {
      await forAllSeedsAsync(poker99Games, (seed, log) async {
        final (s0, script) = poker99Script(Random(seed), players, log);
        final single = await SingleBackend.start<Poker99State>(
          userId: user,
          botIds: players.skip(1).toList(),
          delegate: _FixedStartPoker99(s0),
          initialCustomState: Poker99State(participants: [], seats: [], currentPlayerId: ''),
        );
        final online = await OnlineBackend.start<Poker99State>(
          playerIds: players,
          maxPlayers: 6,
          newDelegate: () => _FixedStartPoker99(s0),
        );
        await replayAndCompare(single, online, script, log);
      });
    });
  });
}

/// 腳本裡的一步：哪位玩家送了什麼動作。
typedef Step = ({String playerId, String action, Map<String, dynamic> payload});

/// 用固定的種子 0..count-1 各跑一次 [body]；失敗時附上種子與腳本。
Future<void> forAllSeedsAsync(int count, Future<void> Function(int seed, List<String> log) body) async {
  for (var seed = 0; seed < count; seed++) {
    final log = <String>[];
    try {
      await body(seed, log);
    } catch (e) {
      throw StateError('seed=$seed 失敗：$e\n步驟：\n${log.join('\n')}');
    }
  }
}

Room _room(List<String> ids) => Room(
      creatorUid: ids.first,
      managerUid: ids.first,
      title: 'differential test',
      maxPlayers: ids.length,
      state: 'open',
      body: '',
      matchMode: '',
      visibility: 'public',
      randomizeSeats: true,
      participants: ids.map((id) => ParticipantInfo(id: id, name: id)).toList(),
    );

/// 大老二：純 delegate 隨機打一局，回傳初始狀態（JSON）與動作腳本。
/// 打法同 big_two_property_test.dart，另外穿插應被忽略的動作。
(String, List<Step>) bigTwoScript(Random random, List<String> ids, List<String> log) {
  final delegate = BigTwoDelegate(random: random);
  final room = _room(ids);
  var state = delegate.initializeGame(room);
  final s0 = jsonEncode(state.toJson());
  log.add('開局 seats=${state.seats}');
  final script = <Step>[];

  void add(String pid, String action, Map<String, dynamic> payload) {
    script.add((playerId: pid, action: action, payload: payload));
    log.add('$pid $action $payload');
    state = delegate.processAction(room, state, action, pid, payload);
  }

  List<String> hand(String uid) => state.participants.firstWhere((p) => p.uid == uid).cards;

  for (var step = 0; step < 1000 && state.winner == null; step++) {
    final pid = state.currentPlayerId;
    // 應被忽略：不是自己回合的人出牌
    final other = state.seats.firstWhere((uid) => uid != pid);
    if (random.nextInt(4) == 0 && hand(other).isNotEmpty) {
      add(other, 'play_cards', {'cards': [hand(other).first]});
    }
    final following = state.lockedHandType.isNotEmpty;
    // 應被忽略：第一手或自由出牌時 pass
    if (!following && random.nextInt(4) == 0) add(pid, 'pass_turn', {});

    final combos = delegate.getAllPlayableCombinations(state, hand(pid).toPlayingCards());
    if (following && (combos.isEmpty || random.nextInt(3) == 0)) {
      add(pid, 'pass_turn', {});
    } else {
      add(pid, 'play_cards', {'cards': combos[random.nextInt(combos.length)].toStringCards()});
    }
  }
  return (s0, script);
}

/// Poker 99：純 delegate 隨機打一局，回傳初始狀態（JSON）與動作腳本。
/// 打法同 poker_99_property_test.dart，另外穿插應被忽略的動作。
(String, List<Step>) poker99Script(Random random, List<String> ids, List<String> log) {
  final delegate = Poker99Delegate(random: random);
  final room = _room(ids);
  var state = delegate.initializeGame(room);
  final s0 = jsonEncode(state.toJson());
  log.add('開局 seats=${state.seats}');
  final script = <Step>[];

  void add(String pid, Poker99PlayPayload payload) {
    script.add((playerId: pid, action: 'play_cards', payload: payload.toJson()));
    log.add('$pid play_cards ${payload.toJson()}');
    state = delegate.processAction(room, state, 'play_cards', pid, payload.toJson());
  }

  List<String> hand(String uid) => state.participants.firstWhere((p) => p.uid == uid).cards;

  for (var step = 0; step < 54 && state.winner == null; step++) {
    final pid = state.currentPlayerId;
    // 應被忽略：不是自己回合的人出牌
    final other = state.seats.firstWhere((uid) => uid != pid);
    if (random.nextInt(4) == 0 && hand(other).isNotEmpty) {
      add(other, Poker99PlayPayload(cards: [hand(other).first], action: Poker99Action.skip));
    }
    final playable = delegate.getPlayableCards(state, hand(pid).toPlayingCards());
    final card = playable[random.nextInt(playable.length)];
    add(pid, randomMove(random, state, card, pid));
  }
  return (s0, script);
}

class _FixedStartBigTwo extends BigTwoDelegate {
  final String s0;
  _FixedStartBigTwo(this.s0);

  /// 每次都回傳初始狀態的新副本，兩個後端不共用物件。
  @override
  BigTwoState initializeGame(Room room) => BigTwoState.fromJson(jsonDecode(s0));
}

class _FixedStartPoker99 extends Poker99Delegate {
  final String s0;
  _FixedStartPoker99(this.s0);

  @override
  Poker99State initializeGame(Room room) => Poker99State.fromJson(jsonDecode(s0));
}

FirestoreTurnBasedGameController<T> _controller<T extends TurnBasedCustomState>(
    FakeFirebaseFirestore store, String uid, TurnBasedGameDelegate<T> delegate) {
  return FirestoreTurnBasedGameController<T>(
    store: store,
    auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
    delegate: delegate,
    collectionName: 'rooms',
    settingsController: SettingsController(store: MemoryOnlySettingsPersistence()),
  );
}

/// 把狀態轉成可比較的字串（gameStatus、currentPlayerId、winner、customState）。
String _snapshot<T extends TurnBasedCustomState>(TurnBasedGameState<T>? s, TurnBasedGameDelegate<T> delegate) =>
    s == null ? 'null' : jsonEncode(s.toJson(delegate));

/// 輪詢到 [done] 成立；逾時就丟出 [describe] 的內容。
Future<void> _waitUntil(bool Function() done, String Function() describe,
    {Duration timeout = const Duration(seconds: 2)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!done()) {
    if (DateTime.now().isAfter(deadline)) throw TestFailure(describe());
    await Future<void>.delayed(const Duration(milliseconds: 1));
  }
}

/// 單機後端：照 FirestoreXxxController 的接法建 BotContext；機器人的動作由測試照腳本送，
/// 走的路和 AI 一樣：用 onBotsAction 收到的狀態與房間 processAction，再 updateStateAndAddStream。
class SingleBackend<T extends TurnBasedCustomState> {
  final String userId;
  final TurnBasedGameDelegate<T> delegate;
  final FirestoreTurnBasedGameController<T> controller;
  late final BotContext<T> context;
  TurnBasedGameState<T>? _botsState;
  RoomState? _botsRoom;

  SingleBackend._(this.userId, this.delegate, this.controller);

  static Future<SingleBackend<T>> start<T extends TurnBasedCustomState>({
    required String userId,
    required List<String> botIds,
    required TurnBasedGameDelegate<T> delegate,
    required T initialCustomState,
  }) async {
    final backend = SingleBackend<T>._(userId, delegate, _controller<T>(FakeFirebaseFirestore(), userId, delegate));
    backend.context = BotContext<T>(
      userInfo: ParticipantInfo(id: userId, name: userId),
      botsInfo: botIds.map((id) => ParticipantInfo(id: id, name: id)).toList(),
      controller: backend.controller,
      delegate: delegate,
      initialCustomState: initialCustomState,
      onBotsAction: (gameState, roomState) {
        backend._botsState = gameState;
        backend._botsRoom = roomState;
      },
    );
    // 正式流程裡控制器在畫面建立時就存在，到按「開始」時房間串流的初始 null 早已送達；
    // 這裡等它送達再開局，避免把剛推的開局狀態蓋掉（bot-mode.md 已知問題：房間更新會覆寫單機狀態）
    await pumpEventQueue();
    backend.context.createRoom();
    backend.context.startGame();
    return backend;
  }

  String get view => _snapshot(controller.gameStateStream.value, delegate);

  void send(Step step) {
    if (step.playerId == userId) {
      context.sendAction(step.action, payload: step.payload);
    } else {
      final state = _botsState;
      if (state == null) throw TestFailure('機器人 ${step.playerId} 沒有收到過狀態');
      context.updateStateAndAddStream(
          delegate.processAction(_botsRoom!.room!, state.customState, step.action, step.playerId, step.payload));
    }
  }

  void dispose() => controller.dispose();
}

/// 線上後端：每位玩家一個控制器，共用同一個 FakeFirebaseFirestore；第一位是房主。
class OnlineBackend<T extends TurnBasedCustomState> {
  final Map<String, FirestoreTurnBasedGameController<T>> controllers;
  final TurnBasedGameDelegate<T> delegate;

  OnlineBackend._(this.controllers, this.delegate);

  static Future<OnlineBackend<T>> start<T extends TurnBasedCustomState>({
    required List<String> playerIds,
    required int maxPlayers,
    required TurnBasedGameDelegate<T> Function() newDelegate,
  }) async {
    final store = FakeFirebaseFirestore();
    final controllers = {for (final id in playerIds) id: _controller<T>(store, id, newDelegate())};
    final backend = OnlineBackend._(controllers, newDelegate());
    final manager = controllers[playerIds.first]!;

    for (final id in playerIds) {
      await controllers[id]!.matchAndJoinRoom(maxPlayers: maxPlayers);
    }
    await _waitUntil(
      () => manager.roomStateController.roomStateStream.value?.room?.participants.length == playerIds.length,
      () => '線上配對沒有湊齊 ${playerIds.length} 人',
    );
    // 未滿上限時由房主送 start_game（bot-mode.md「模式選擇」）
    if (playerIds.length < maxPlayers) {
      await _waitUntil(() => manager.gameStateStream.value != null, () => '線上沒有進入 matching');
      await manager.startGame();
    }
    return backend;
  }

  Map<String, String> get views =>
      {for (final e in controllers.entries) e.key: _snapshot(e.value.gameStateStream.value, delegate)};

  bool get hasPendingRequests =>
      controllers.values.any((c) => c.roomStateController.roomStateStream.value?.requests.isNotEmpty ?? false);

  Future<void> send(Step step) => controllers[step.playerId]!.sendGameAction(step.action, payload: step.payload);

  void dispose() {
    for (final c in controllers.values) {
      c.dispose();
    }
  }
}

/// 開局後先比一次，接著每送一步比一次；兩邊不一樣就失敗。
Future<void> replayAndCompare<T extends TurnBasedCustomState>(
    SingleBackend<T> single, OnlineBackend<T> online, List<Step> script, List<String> log) async {
  Future<void> compare(String when) => _waitUntil(
        () => !online.hasPendingRequests && online.views.values.every((v) => v == single.view),
        () {
          // 線上各玩家看到的相同時只印一次
          final byView = <String, List<String>>{};
          online.views.forEach((id, v) => byView.putIfAbsent(v, () => []).add(id));
          return '$when 兩種模式的狀態不同\n單機：${single.view}\n'
              '${byView.entries.map((e) => '線上 ${e.value.join(',')}：${e.key}').join('\n')}'
              '${online.hasPendingRequests ? '\n線上仍有未處理的請求' : ''}';
        },
      );

  try {
    await compare('開局後');
    for (var i = 0; i < script.length; i++) {
      single.send(script[i]);
      await online.send(script[i]);
      await compare('第 $i 步（${script[i].playerId} ${script[i].action}）後');
    }
  } finally {
    single.dispose();
    online.dispose();
  }
}

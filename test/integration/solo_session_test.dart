import 'dart:async';
import 'dart:math';

import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/big_two_state.dart';
import 'package:ok_multipl_poker/game_internals/big_two_delegate.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/multiplayer/big_two_ai/big_two_play_cards_ai.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_big_two_controller.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

/// 整合測試（控制器層，不經過 UI）：使用者一個人玩大老二（docs/specs/bot-mode.md「模式選擇」、room.md「離開房間」）。
///
/// 照遊戲畫面的呼叫順序直接呼叫控制器（big_two_board_widget.dart：建立 → 按配對 → 等待中按開始
/// → 出牌 → leaveRoom 不等完成就導回主選單並 dispose）。再進來時畫面重建，所以第二局用新的控制器。
/// 自己的出牌也用機器人的選牌方法；Firebase 用 FakeFirebaseFirestore 與 MockFirebaseAuth。
void main() {
  late FakeFirebaseFirestore store;
  late MockFirebaseAuth auth;
  late SettingsController settings;
  late String uid;

  setUp(() {
    store = FakeFirebaseFirestore();
    auth = MockFirebaseAuth(signedIn: true);
    settings = SettingsController(store: MemoryOnlySettingsPersistence());
    uid = auth.currentUser!.uid;
  });

  _Session newSession(int seed, List<String> log) =>
      _Session(store, auth, settings, delegate: BigTwoDelegate(random: Random(seed)), log: log);

  test('一個人打完一局、離開，再進新房輪到自己三次，牌局都不會被線上房間的更新蓋掉', () async {
    final log = <String>[];

    // 第一局：打到有人贏
    final first = newSession(1, log);
    await first.open();
    expect(first.latest?.gameStatus, GameStatus.playing, reason: '只有自己時按開始，應進入單機牌局\n${log.join('\n')}');
    expect(first.latest!.customState.seats, contains(uid));
    while (await first.waitMyTurnOrFinished(uid)) {
      await first.takeTurn(uid);
    }
    expect(first.latest!.customState.winner, isNotNull, reason: '一局正常結束，有贏家');

    // 離開：畫面呼叫 leaveRoom 不等完成，立刻導回主選單、銷毀控制器
    unawaited(first.controller.leaveRoom());
    first.close();
    await pumpEventQueue();
    first.expectNeverOverwritten();
    expect((await store.collection('big_two_rooms').get()).docs, isEmpty, reason: '離開後不留線上房間');

    // 第二局：重新進入，新的控制器
    final second = newSession(2, log);
    await second.open();
    final start = second.latest!.customState;
    expect(second.latest!.gameStatus, GameStatus.playing, reason: '第二局也應進入單機牌局\n${log.join('\n')}');
    expect(start.discardCards, isEmpty, reason: '是新的牌局，沒有上一局出過的牌');
    expect(start.participants.map((p) => p.cards.length), everyElement(13), reason: '四人各 13 張');

    for (var turn = 1; turn <= 3; turn++) {
      expect(await second.waitMyTurnOrFinished(uid), isTrue, reason: '第 $turn 次輪到自己前牌局不應結束');
      await second.takeTurn(uid);
    }
    second.close();
    second.expectNeverOverwritten();
  }, timeout: const Timeout(Duration(minutes: 2)));

  test('切到單機後，舊的線上房間又送來更新，單機牌局不會被蓋掉', () async {
    final log = <String>[];
    final session = newSession(3, log);

    final roomId = await session.controller.matchRoom();
    await session.waitUntil(() => session.latest?.gameStatus == GameStatus.matching, '配對後進入等待中');
    final roomRef = store.collection('big_two_rooms').doc(roomId);
    final roomData = (await roomRef.get()).data()!;
    await session.controller.startGame();
    await pumpEventQueue();
    expect(session.latest?.gameStatus, GameStatus.playing);

    // 模擬線上房間的更新比單機開局晚送到
    await roomRef.set(roomData);
    await pumpEventQueue();

    session.close();
    session.expectNeverOverwritten();
  });
}

/// 一個遊戲畫面的生命週期：建立控制器、記錄 gameStateStream 推上來的每個狀態。
class _Session {
  final FirestoreBigTwoController controller;
  final BigTwoDelegate delegate;
  final List<String> log;
  final List<TurnBasedGameState<BigTwoState>?> states = [];
  late final StreamSubscription _subscription;

  _Session(FakeFirebaseFirestore store, MockFirebaseAuth auth, SettingsController settings,
      {required this.delegate, required this.log})
      : controller = FirestoreBigTwoController(
          firestore: store,
          auth: auth,
          settingsController: settings,
          delegate: delegate,
        ) {
    _subscription = controller.gameStateStream.listen(states.add);
  }

  TurnBasedGameState<BigTwoState>? get latest => states.isEmpty ? null : states.last;

  /// 按配對，等畫面顯示等待中（房間已送到）再按開始；之後等 Firestore 的事件（包含刪除房間）都送完。
  Future<void> open() async {
    await controller.matchRoom();
    await waitUntil(() => latest?.gameStatus == GameStatus.matching, '配對後進入等待中');
    await controller.startGame();
    await pumpEventQueue();
    await Future<void>.delayed(const Duration(milliseconds: 50));
  }

  /// 等到輪到 [uid] 回傳 true，牌局結束回傳 false。
  Future<bool> waitMyTurnOrFinished(String uid) async {
    await waitUntil(
      () =>
          latest?.gameStatus == GameStatus.finished ||
          (latest?.gameStatus == GameStatus.playing && latest!.customState.currentPlayerId == uid),
      '輪到自己或牌局結束',
    );
    return latest!.gameStatus == GameStatus.playing;
  }

  /// 用機器人的選牌方法（findBestMove）決定出牌或 pass，等狀態反映這個動作才返回。
  Future<void> takeTurn(String uid) async {
    final state = latest!.customState;
    final hand = state.participants.firstWhere((p) => p.uid == uid).cards;
    final move = BigTwoPlayCardsAI(aiUserId: uid, delegate: delegate, onAction: (_) {})
        .findBestMove(state, hand.toPlayingCards());

    if (move == null) {
      log.add('$uid pass');
      await controller.passTurn();
      await waitUntil(() => latest?.customState.currentPlayerId != uid, '自己 pass 之後換人');
      return;
    }
    log.add('$uid 出 $move');
    await controller.playCards(move.toPlayingCards());
    await waitUntil(
      () => latest?.customState.participants.firstWhere((p) => p.uid == uid).cards.length == hand.length - move.length,
      '出的牌離開手牌',
    );
  }

  /// 開局之後，gameStateStream 只能是進行中或已結束，不應出現 null 或等待中（被線上房間的更新蓋掉）。
  void expectNeverOverwritten() {
    final started = states.indexWhere((s) => s?.gameStatus == GameStatus.playing);
    expect(started, isNot(-1), reason: '從未進入牌局');
    final after = states.sublist(started);
    expect(
        after.where((s) => s == null || (s.gameStatus != GameStatus.playing && s.gameStatus != GameStatus.finished)),
        isEmpty,
        reason: '開局後狀態被蓋掉：${after.map((s) => s?.gameStatus).toList()}\n${log.join('\n')}');
  }

  void close() {
    _subscription.cancel();
    controller.dispose();
  }

  Future<void> waitUntil(bool Function() done, String what) async {
    final deadline = DateTime.now().add(const Duration(seconds: 10));
    while (!done()) {
      if (DateTime.now().isAfter(deadline)) {
        throw TestFailure('等不到：$what；目前狀態 ${latest?.gameStatus}\n${log.join('\n')}');
      }
      await Future<void>.delayed(const Duration(milliseconds: 10));
    }
  }
}

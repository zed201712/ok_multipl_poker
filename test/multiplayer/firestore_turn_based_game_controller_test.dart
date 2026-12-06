import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter_test/flutter_test.dart';
import 'tic_tac_toe_delegate.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/test/stream_asserter.dart';

import 'seed_room.dart';

void main() {
  group('FirestoreTurnBasedGameController with Mock Controller', () {
    final delegate = TicTacToeDelegate();
    late FirebaseFirestore store;
    late MockFirebaseAuth authP1;
    late MockFirebaseAuth authP2;
    late FirestoreTurnBasedGameController<TicTacToeState> gameControllerP1;
    late FirestoreTurnBasedGameController<TicTacToeState> gameControllerP2;
    late SettingsController p1Settings;
    late SettingsController p2Settings;

    setUp(() {
      print("____________\nsetUp");
      store = FakeFirebaseFirestore();
      authP1 = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'p1'));
      authP2 = MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'p2'));

      p1Settings = SettingsController(store: MemoryOnlySettingsPersistence());
      p2Settings = SettingsController(store: MemoryOnlySettingsPersistence());
      gameControllerP1 = FirestoreTurnBasedGameController<TicTacToeState>(
        store: store,
        auth: authP1,
        delegate: delegate,
        settingsController: p1Settings,
      );

      gameControllerP2 = FirestoreTurnBasedGameController<TicTacToeState>(
        store: store,
        auth: authP2,
        delegate: delegate,
        settingsController: p2Settings,
      );
    });

    Future<void> waitStreamPredicate(StreamPredicate<TurnBasedGameState<TicTacToeState>?> streamPredicate) async {
      final start = DateTime.now();
      await StreamAsserter<TurnBasedGameState<TicTacToeState>?>(
        gameControllerP1.gameStateStream,
        [
          streamPredicate,
        ],
      ).expectWait(timeout: Duration(seconds: 1));
      print("wait ${streamPredicate.reason}, cost time: ${DateTime.now().difference(start).inMilliseconds} ms");
    }

    /// 房間文件；被刪除時為 null。
    Future<Room?> roomDoc() async {
      final doc = await store.collection('rooms').doc('r').get();
      return doc.exists ? Room.fromFirestore(doc) : null;
    }

    Future<void> waitRoom(bool Function(Room? room) predicate, String reason) async {
      final end = DateTime.now().add(const Duration(seconds: 1));
      while (!predicate(await roomDoc())) {
        if (DateTime.now().isAfter(end)) fail('等不到：$reason');
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    }

    /// 進房並等控制器收到房間。
    Future<void> setRoomAndWait(FirestoreTurnBasedGameController<TicTacToeState> controller) async {
      controller.setRoomId('r');
      await controller.roomStateController.roomStateStream.firstWhere((s) => s?.room != null);
    }

    /// 配對在等待畫面完成；兩人帶著房號進入同一間房（docs/specs/room.md「進入點」）。
    Future<void> enterRoom({String state = 'playing'}) async {
      await seedRoom(store, 'r', ['p1', 'p2'], state: state);
      await setRoomAndWait(gameControllerP1);
      await setRoomAndWait(gameControllerP2);
    }

    test('full game flow: enter, start, play, and leave', () async {
      final start = DateTime.now();

      // 驗證玩家一的遊戲狀態流
      final p1Expectation = StreamAsserter<TurnBasedGameState<TicTacToeState>?>(
          gameControllerP1.gameStateStream,
          [
            // 初始 null 狀態
            StreamPredicate(predicate: (val) => val == null, reason: 'Should be null'),
            // 房主開局
            StreamPredicate(predicate: (val) => val?.gameStatus == GameStatus.playing, reason: 'playing'),
            // 驗證玩家一的狀態更新：遊戲開始
            // StreamPredicate(
            //     predicate: (val) => val?.gameStatus == GameStatus.playing &&
            //         val?.customState.board == List.filled(9, ''),
            //     reason: 'playing'),
            // 驗證棋盤更新
            StreamPredicate(predicate: (val) => val?.customState.board[0] == 'X', reason: 'board[0]'),
            // // 玩家二下第一步
            StreamPredicate(predicate: (val) => val?.customState.board[1] == 'O', reason: 'board[1]'),
          ],
          // onData: (data) {
          //   print(data?.forPrintJson(delegate) ?? 'nil');
          // }
      );

      // 驗證玩家二的狀態流
      final p2Expectation = StreamAsserter<TurnBasedGameState<TicTacToeState>?>(
        gameControllerP2.gameStateStream,
        [
          // 初始 null 狀態
          StreamPredicate(predicate: (val) => val == null, reason: 'Should be null'),
          // 成功加入房間，遊戲開始
          StreamPredicate(predicate: (val) => val?.gameStatus == GameStatus.playing, reason: 'playing'),
        ],
      );

      await enterRoom();

      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => (val?.gameStatus == GameStatus.playing), reason: 'playing'),
      );
      // 玩家一下第一步
      await gameControllerP1.sendGameAction('place_mark', payload: {'index': 0});

      // 玩家二下第一步
      await gameControllerP2.sendGameAction('place_mark', payload: {'index': 1});
      // 玩家二離開房間
      await gameControllerP2.leaveRoom();

      await waitRoom((room) => room?.participants.length == 1, 'leaveRoom');

      final p1Assert = await p1Expectation.expectWait(timeout: Duration(seconds: 1));
      final p2Assert = await p2Expectation.expectWait(timeout: Duration(seconds: 1));
      print("cost time: ${DateTime.now().difference(start).inMilliseconds}");
      print("p1 PendingReasons: ${p1Expectation.getPendingReasons()}");
      print("p2 PendingReasons: ${p2Expectation.getPendingReasons()}");
      expect(p1Assert, isTrue);
      expect(p2Assert, isTrue);

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

    test('game restart flow', () async {
      final start = DateTime.now();

      // 驗證玩家一的遊戲狀態流
      final p1Expectation = StreamAsserter<TurnBasedGameState<TicTacToeState>?>(
        gameControllerP1.gameStateStream,
        [
          // 初始 null 狀態
          StreamPredicate(predicate: (val) => val == null, reason: 'Should be null'),
          // 驗證棋盤
          StreamPredicate(predicate: (val) => val?.customState.board[0] == 'X', reason: 'board[0]'),
          StreamPredicate(predicate: (val) => val?.customState.board[1] == 'O', reason: 'board[1]'),
          StreamPredicate(predicate: (val) => val?.customState.board[2] == 'X', reason: 'board[2]'),
          StreamPredicate(predicate: (val) => val?.customState.board[3] == 'O', reason: 'board[3]'),
          StreamPredicate(predicate: (val) => val?.customState.board[4] == 'X', reason: 'board[4]'),
          StreamPredicate(predicate: (val) => val?.customState.board[5] == 'O', reason: 'board[5]'),
          StreamPredicate(predicate: (val) => val?.customState.board[6] == 'X', reason: 'board[6]'),
          StreamPredicate(predicate: (val) => val?.customState.board[6] == 'X', reason: 'board[6]'),
          StreamPredicate(predicate: (val) => val?.gameStatus == GameStatus.finished &&
              val?.customState.winner != null, reason: 'winner'),
          StreamPredicate(predicate: (val) => equals(List.filled(9, "")).matches(val?.customState.board, {}), reason: 'reset board'),
        ],
        onData: (data) {
          //print(data?.forPrintJson(delegate) ?? 'nil');
          //print(data?.customState.restartRequesters ?? 'nil');
        }
      );
      await enterRoom();

      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => (val?.gameStatus == GameStatus.playing), reason: 'playing'),
      );
      // X O X
      // O X O
      // X
      await gameControllerP1.sendGameAction('place_mark', payload: {'index': 0}); // X
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[0] == 'X', reason: 'board[0]'),
      );
      await gameControllerP2.sendGameAction('place_mark', payload: {'index': 1}); // O
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[1] == 'O', reason: 'board[1]'),
      );
      await gameControllerP1.sendGameAction('place_mark', payload: {'index': 2}); // X
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[2] == 'X', reason: 'board[2]'),
      );
      await gameControllerP2.sendGameAction('place_mark', payload: {'index': 3}); // O
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[3] == 'O', reason: 'board[3]'),
      );
      await gameControllerP1.sendGameAction('place_mark', payload: {'index': 4}); // X
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[4] == 'X', reason: 'board[4]'),
      );
      await gameControllerP2.sendGameAction('place_mark', payload: {'index': 5}); // O
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => val?.customState.board[5] == 'O', reason: 'board[1]'),
      );
      await gameControllerP1.sendGameAction('place_mark', payload: {'index': 6}); // X wins

      await waitStreamPredicate(
          StreamPredicate(predicate: (val) => val?.gameStatus == GameStatus.finished &&
              val?.customState.winner != null, reason: 'winner')
      );

      // 1. 玩家二請求重置
      await gameControllerP2.sendGameAction('request_restart');
      await waitStreamPredicate(
        StreamPredicate(predicate: (val) => (val?.customState.restartRequesters.length ?? 0) > 0, reason: 'reset board'),
      );

      // 2. 玩家一請求重置
      await gameControllerP1.sendGameAction('request_restart');

      final p1Assert = await p1Expectation.expectWait(timeout: Duration(seconds: 1));
      print("cost time: ${DateTime.now().difference(start).inMilliseconds}");
      print("p1 PendingReasons: ${p1Expectation.getPendingReasons()}");
      expect(p1Assert, isTrue);

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

    test('leaveRoom: non-manager leaves', () async {
      // Setup: a 2-player room
      await enterRoom();
      final p1Uid = authP1.currentUser!.uid;
      expect((await roomDoc())!.managerUid, p1Uid); // P1 is the manager

      // Action: P2 (non-manager) leaves
      await gameControllerP2.leaveRoom();

      // Verification
      await waitRoom((room) => room?.participants.length == 1, 'Wait for P2 to leave');

      final room = (await roomDoc())!;
      expect(room.participants.length, 1);
      expect(room.participants.first.id, p1Uid);
      expect(room.managerUid, p1Uid); // Manager should not change

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

    test('leaveRoom: manager leaves with successor', () async {
      // Setup: a 2-player room
      await enterRoom();
      final p1Uid = authP1.currentUser!.uid;
      final p2Uid = authP2.currentUser!.uid;
      expect((await roomDoc())!.managerUid, p1Uid); // P1 is the manager

      // Action: P1 (manager) leaves
      await gameControllerP1.leaveRoom();
      
      // Verification: P2 should become the new manager
      await waitRoom((room) => room?.managerUid == p2Uid && room?.participants.length == 1,
          'Wait for manager handover and P1 leave');

      final room = (await roomDoc())!;
      expect(room.participants.length, 1);
      expect(room.participants.first.id, p2Uid);
      expect(room.managerUid, p2Uid); // P2 is the new manager

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

    test('leaveRoom: last player leaves, deleting the room', () async {
      // Setup: a 1-player room
      await seedRoom(store, 'r', ['p1'], state: 'open');
      await setRoomAndWait(gameControllerP1);

      // Action: The last player leaves
      await gameControllerP1.leaveRoom();

      // Verification: The room should be deleted
      await waitRoom((room) => room == null, 'Wait for room deletion');

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

    test('有人離開：留下的人照樣收到遊戲狀態，房間成員少了他（docs/specs/result-panel.md「有人離開」）', () async {
      await enterRoom();
      await waitStreamPredicate(StreamPredicate(
          predicate: (val) => val?.gameStatus == GameStatus.playing, reason: 'playing'));
      expect(gameControllerP1.gameStateStream.value?.roomMemberIds, {'p1', 'p2'});

      await gameControllerP2.leaveRoom();

      await waitStreamPredicate(StreamPredicate(
          predicate: (val) => val != null && val.roomMemberIds?.length == 1, reason: 'p2 已不在房間成員裡'));
      expect(gameControllerP1.gameStateStream.value?.roomMemberIds, {'p1'});
      expect(gameControllerP1.gameStateStream.value?.customState.playerIds, containsAll(['p1', 'p2']),
          reason: '牌局資料裡還有離開的人');

      gameControllerP1.dispose();
      gameControllerP2.dispose();
    });

  });

  test('非房主的一筆遊戲請求，房主只套用一次（docs/specs/turn-based-sync.md「遊戲動作」）', () async {
    final store = FakeFirebaseFirestore();
    final delegate = _CountingDelegate();
    FirestoreTurnBasedGameController<TicTacToeState> newController(String uid) => FirestoreTurnBasedGameController(
          store: store,
          auth: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid)),
          delegate: delegate,
          settingsController: SettingsController(store: MemoryOnlySettingsPersistence()),
        );
    final host = newController('p1');
    final guest = newController('p2');
    await seedRoom(store, 'r', ['p1', 'p2']);
    host.setRoomId('r');
    guest.setRoomId('r');
    await guest.gameStateStream.firstWhere((s) => s?.gameStatus == GameStatus.playing);

    await host.sendGameAction('place_mark', payload: {'index': 0});
    await guest.gameStateStream.firstWhere((s) => s?.customState.board[0] == 'X');
    await guest.sendGameAction('place_mark', payload: {'index': 1});
    await guest.gameStateStream.firstWhere((s) => s?.customState.board[1] == 'O');
    await Future<void>.delayed(const Duration(milliseconds: 300));

    expect(delegate.calls.where((c) => c == 'p2:place_mark'), hasLength(1));
    expect(delegate.calls.where((c) => c == 'p1:place_mark'), hasLength(1), reason: '房主自己的本地請求也只套用一次');
    host.dispose();
    guest.dispose();
  });
}

/// 記下每一次 processAction，用來檢查同一筆請求有沒有被套用兩次。
class _CountingDelegate extends TicTacToeDelegate {
  final List<String> calls = [];

  @override
  TicTacToeState processAction(
      Room room, TicTacToeState currentState, String actionName, String participantId, Map<String, dynamic> payload) {
    calls.add('$participantId:$actionName');
    return super.processAction(room, currentState, actionName, participantId, payload);
  }
}

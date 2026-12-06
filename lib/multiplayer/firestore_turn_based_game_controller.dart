import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/room_request.dart';
import 'package:ok_multipl_poker/entities/room_state.dart';
import 'package:ok_multipl_poker/multiplayer/game_status.dart';
import 'package:ok_multipl_poker/services/error_message_service.dart';
import 'package:rxdart/rxdart.dart';

import '../settings/settings.dart';
import 'firestore_room_state_controller.dart';
import 'turn_based_game_delegate.dart';
import 'turn_based_game_state.dart';

class FirestoreTurnBasedGameController<T extends TurnBasedCustomState> {
  final TurnBasedGameDelegate<T> _delegate;

  late final FirestoreRoomStateController roomStateController;
  final ErrorMessageService errorMessageService = ErrorMessageService();

  Room? _currentRoom;

  final _gameStateController = BehaviorSubject<TurnBasedGameState<T>?>.seeded(null);
  StreamSubscription? _roomStateSubscription;
  // 刪除生效前的房間更新還會帶著同一筆請求，見 docs/specs/turn-based-sync.md「遊戲動作」
  final Set<String> _appliedRequestIds = {};

  FirestoreTurnBasedGameController({
    required FirebaseAuth auth,
    required FirebaseFirestore store,
    required TurnBasedGameDelegate<T> delegate,
    required SettingsController settingsController,
  }) : _delegate = delegate {
      roomStateController = FirestoreRoomStateController(store, auth, settingsController);

    _roomStateSubscription = roomStateController.roomStateStream.listen(_onRoomStateChanged);
  }

  ValueStream<TurnBasedGameState<T>?> get gameStateStream => _gameStateController.stream;

  /// 除錯視窗看到的完整狀態，見 docs/specs/debug-connection.md。
  Stream<ConnectionSnapshot> get connectionSnapshotStream => Rx.combineLatest3(
        roomStateController.roomsStream.startWith(const []),
        roomStateController.roomStateStream,
        gameStateStream,
        (List<Room> rooms, RoomState? roomState, TurnBasedGameState<T>? gameState) => buildConnectionSnapshot(
          uid: roomStateController.currentUserId,
          collection: roomStateController.collectionName,
          roomState: roomState,
          rooms: rooms,
          gameState: gameState?.toJson(_delegate),
        ),
      );

  bool isCurrentUserManager() {
    if (_currentRoom == null) return false;
    return _isCurrentUserTheManager(_currentRoom!);
  }

  bool _isCurrentUserTheManager(Room room) {
    return roomStateController.currentUserId == room.managerUid;
  }

  T? getCustomGameState() {
    return _gameStateController.value?.customState;
  }

  void debugLocalAddStream(TurnBasedGameState<T> customGameState) {
    _gameStateController.add(customGameState);
  }

  Future<bool> updateCustomGameState(T customGameState) async {
    final room = roomStateController.roomStateStream.value?.room;
    if (room == null) return false;

    final gameState = _gameStateController.value;
    if (gameState == null) return false;
    final updatedGameState = gameState.copyWith(customState: customGameState);
    final serializedState = jsonEncode(updatedGameState.toJson(_delegate));
    await roomStateController.updateRoom(roomId: room.roomId, data: {'body': serializedState});
    return true;
  }

  void _onRoomStateChanged(RoomState? roomState) {
    _currentRoom = roomState?.room;
    if (roomState == null || roomState.room == null) {
      _gameStateController.add(null);
      return;
    }

    final room = roomState.room!;
    TurnBasedGameState<T>? gameState;

    if (room.body.isNotEmpty) {
      try {
        gameState = _parseGameState(room.body)
            .copyWith(roomMemberIds: room.participants.map((p) => p.id).toSet());
        _gameStateController.add(gameState);
      } catch (e) {
        errorMessageService.showError("Failed to parse game state: $e");
        _gameStateController.add(null);
      }
    } else {
      // 等待中 body 一律為空；房間開打後由房主開局，見 docs/specs/turn-based-sync.md
      if (_isCurrentUserTheManager(room) && room.state == 'playing') {
        _handleStartGame();
        return;
      }
      _gameStateController.add(null);
    }

    if (_isCurrentUserTheManager(room)) {
      _processRequests(room, gameState, roomState.requests);
    }
  }

  void _processRequests(Room room, TurnBasedGameState<T>? currentState, List<RoomRequest> requests) {
    // 其他請求由房間控制器處理
    for (final request in requests.where((r) => r.body['action'] == 'game_action')) {
      if (_appliedRequestIds.contains(request.requestId)) continue;
      if (currentState != null) {
        _appliedRequestIds.add(request.requestId);
        _handleGameAction(room, currentState, request);
      }
      if (!request.isLocal) roomStateController.deleteRequest(roomId: request.roomId, requestId: request.requestId);
    }
  }

  void _handleStartGame() {
    final room = roomStateController.roomStateStream.value?.room;
    if (room == null) return;

    final initialCustomState = _delegate.initializeGame(room);
    final newGameState = TurnBasedGameState(
      gameStatus: GameStatus.playing,
      currentPlayerId: _delegate.getCurrentPlayer(initialCustomState),
      winner: null,
      customState: initialCustomState,
    );

    _updateRoomWithState(newGameState);
  }

  void _handleGameAction(Room room, TurnBasedGameState<T> currentState, RoomRequest request) {
    final actionName = request.body['name'] as String;
    final payload = request.body['payload'] as Map<String, dynamic>;
    _applyAction(room, currentState, request.participantId, actionName, payload);
  }

  /// 只有房主能用：以 [playerId] 的身分套用一個遊戲動作並寫回（例如替電腦玩家出牌）。
  void applyActionAs(String playerId, String actionName, Map<String, dynamic> payload) {
    final room = _currentRoom;
    final currentState = _gameStateController.value;
    if (room == null || currentState == null || !_isCurrentUserTheManager(room)) return;
    _applyAction(room, currentState, playerId, actionName, payload);
  }

  void _applyAction(
      Room room, TurnBasedGameState<T> currentState, String playerId, String actionName, Map<String, dynamic> payload) {
    final updatedCustomState = _delegate.processAction(
      room,
      currentState.customState,
      actionName,
      playerId,
      payload,
    );

    final winner = _delegate.getWinner(updatedCustomState);
    final newStatus = winner != null ? GameStatus.finished : GameStatus.playing;

    final newGameState = currentState.copyWith(
        gameStatus: newStatus,
        currentPlayerId: _delegate.getCurrentPlayer(updatedCustomState),
        winner: winner,
        customState: updatedCustomState);

    final serializedState = jsonEncode(newGameState.toJson(_delegate));
    roomStateController.updateRoom(
        roomId: room.roomId,
        data: {
          'body': serializedState,
          'maxPlayers': room.participants.length,
        }
    );
  }

  Future<void> _updateRoomWithState(TurnBasedGameState<T> gameState) async {
    final room = roomStateController.roomStateStream.value?.room;
    if (room == null) return;

    final serializedState = jsonEncode(gameState.toJson(_delegate));
    await roomStateController.updateRoom(roomId: room.roomId, data: {'body': serializedState});
  }

  TurnBasedGameState<T> _parseGameState(String body) {
    final decodedBody = jsonDecode(body) as Map<String, dynamic>;
    return TurnBasedGameState.fromJson(decodedBody, _delegate);
  }

  /// 遊戲桌帶著房號進來時進入這間房。
  void setRoomId(String roomId) {
    roomStateController.setRoomId(roomId);
  }

  Future<void> leaveRoom() async {
    final roomId = roomStateController.roomStateStream.value?.room?.roomId;
    // 先同步停止監聽：之後這個房間的更新不會蓋掉 gameStateStream，畫面不等完成就 dispose 也安全
    roomStateController.setRoomId(null);
    if (roomId != null) {
      try {
        await roomStateController.leaveRoom(roomId: roomId);
      } catch (e) {
        errorMessageService.showError("Failed to leave room: $e");
      }
    }
  }

  Future<void> startGame() async {
    final roomId = roomStateController.roomStateStream.value?.room?.roomId;
    if (roomId == null) {
      errorMessageService.showError("You are not currently in a room");
      return;
    }
    try {
      await roomStateController.sendRequest(roomId: roomId, body: {'action': 'start_game'});
    } catch (e) {
      errorMessageService.showError("Failed to send request: $e");
    }
  }

  /// 回傳有沒有送出；失敗時已顯示錯誤。
  Future<bool> sendGameAction(String action, {Map<String, dynamic>? payload}) async {
    final roomId = roomStateController.roomStateStream.value?.room?.roomId;
    if (roomId == null) {
      errorMessageService.showError("You are not currently in a room");
      return false;
    }
    try {
      await roomStateController.sendRequest(
        roomId: roomId,
        body: {
          'action': 'game_action',
          'name': action,
          'payload': payload ?? {},
        },
      );
      return true;
    } catch (e) {
      errorMessageService.showError("Failed to send game action: $e");
      return false;
    }
  }

  void dispose() {
    roomStateController.dispose();
    _roomStateSubscription?.cancel();
    _gameStateController.close();
    errorMessageService.dispose();
  }
}

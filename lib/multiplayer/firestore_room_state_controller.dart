import 'dart:async';
import 'dart:math';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:rxdart/rxdart.dart';
import 'package:uuid/uuid.dart';
import '../entities/game_type.dart';
import '../entities/participant_info.dart';
import '../entities/room.dart';
import '../entities/room_request.dart';
import '../entities/room_response.dart';
import '../entities/room_state.dart';
import '../settings/settings.dart';
import 'matchmaking.dart';

/// Manages all Firestore operations related to room state, requests, and responses.
class FirestoreRoomStateController {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  static const String _collectionName = 'rooms';
  final SettingsController _settingsController;

  /// 房主維護與配對判斷的間隔。
  final Duration _tick;

  /// 加入請求多久沒結果就放棄，見 docs/specs/room.md「配對：我該待哪間」。
  final Duration _joinTimeout;
  final Random _random;

  /// Defines how long a room is considered active without an update.
  static const Duration _aliveTime = aliveTime;

  // Grace period between each participant's attempt to take over the manager role.
  static const Duration _managerTakeoverTimeout = Duration(seconds: 3);

  // Stream controllers for exposing streams to the UI
  final _roomsController = BehaviorSubject<List<Room>>();
  final _roomStateController = BehaviorSubject<RoomState?>.seeded(null);
  final _userIdController = BehaviorSubject<String?>.seeded(null);

  // Internal subscriptions to Firestore streams
  StreamSubscription<RoomState>? _roomStateSubscription;
  StreamSubscription? _dutiesSubscription;
  String? _roomId;

  // 配對狀態
  bool _matching = false;
  GameType? _wish;
  StreamSubscription<List<Room>>? _lobbySubscription;
  ({String roomId, DateTime since})? _pendingJoin;
  final Map<String, Timestamp?> _skipped = {};
  final Set<String> _left = {};
  bool _creating = false;
  bool _evaluating = false;
  bool _evaluateAgain = false;

  // 房主依序處理請求
  static const _roomActions = {'join', 'leave', 'start_game', 'alive', 'end_room'};
  final Set<String> _handledRequestIds = {};
  final Set<String> _endedRoomIds = {};
  Future<void> _requestQueue = Future.value();

  FirestoreRoomStateController(
    this._firestore,
    this._auth,
    this._settingsController, {
    Duration tick = const Duration(seconds: 5),
    Duration joinTimeout = const Duration(seconds: 5),
    Random? random,
  })  : _tick = tick,
        _joinTimeout = joinTimeout,
        _random = random ?? Random() {
    _initializeUser();
  }

  // --- Public Streams & Properties ---

  /// 等待中（`state == open`）的房間；只在配對時有內容。
  ValueStream<List<Room>> get roomsStream => _roomsController.stream;
  ValueStream<RoomState?> get roomStateStream => _roomStateController.stream;
  ValueStream<String?> get userIdStream => _userIdController.stream;
  String? get currentUserId => _userIdController.value;
  String get collectionName => _collectionName;

  // --- Public Methods ---

  Future<void> _initializeUser() async {
    await _signInAnonymously();
    _evaluateMatching(); // 登入前送到的等待列表，登入後才能判斷

    // Add a periodic check to ensure manager duties are performed reliably.
    _dutiesSubscription = Stream.periodic(_tick).listen((_) {
      _performManagerDuties();
      _evaluateMatching();
    });
  }

  Future<void> _signInAnonymously() async {
    User? user = _auth.currentUser;
    user ??= (await _auth.signInAnonymously()).user;
    _userIdController.add(user?.uid);
  }

  void setRoomId(String? roomId) {
    _roomId = roomId;
    _roomStateSubscription?.cancel();
    if (roomId == null || roomId.isEmpty) {
      _roomStateController.add(null);
      return;
    }
    if (currentUserId == null) {
      throw Exception('User not authenticated.');
    }

    final combinedStream = CombineLatestStream.combine3(
      _roomStream(roomId: roomId),
      _getRequestsStream(roomId: roomId),
      _getResponsesStream(roomId: roomId),
      (Room? room, List<RoomRequest> requests, List<RoomResponse> responses) =>
          RoomState(room: room, requests: requests, responses: responses),
    );

    _roomStateSubscription = combinedStream.listen((roomState) {
      _handleRoomStateStream(roomState);
    });
  }

  void _handleRoomStateStream(RoomState roomState) {
    _roomStateController.add(roomState);
    _managerRequestHandler(roomState);
    final room = roomState.room;
    if (room != null) {
      _handleManagerTakeover(room);
      _performManagerDuties();
      if (_matching && room.state == 'playing') _onMyRoomPlaying(room);
    }
  }

  void dispose() {
    _matching = false;
    _lobbySubscription?.cancel();
    _roomStateSubscription?.cancel();
    _dutiesSubscription?.cancel();
    _roomsController.close();
    _roomStateController.close();
    _userIdController.close();
  }

  // --- Room Lifecycle & Management ---

  /// 只維護自己目前的房間，見 docs/specs/room.md「房間存活與房主」。
  void _performManagerDuties() {
    final room = _roomStateController.value?.room;
    if (currentUserId == null || room == null) return;

    if (room.managerUid == currentUserId && room.updatedAt != null) {
      final sinceUpdate = DateTime.now().difference(room.updatedAt!.toDate());

      if (sinceUpdate > _aliveTime) {
        deleteRoom(roomId: room.roomId);
      } else if (sinceUpdate.inSeconds > _aliveTime.inSeconds * 0.5) {
        updateRoom(roomId: room.roomId, data: {});
      }
    }
  }

  Future<String> createRoom({
    String? roomId,
    required String title,
    required int maxPlayers,
    required String matchMode,
    required String visibility,
    required bool randomizeSeats,
    String gameType = '',
    bool quickMatch = false,
  }) async {
    final creatorUid = currentUserId;
    if (creatorUid == null) {
      throw Exception('User not authenticated.');
    }

    final docId = (roomId != null && roomId.isNotEmpty)
        ? roomId
        : _firestore.collection(_collectionName).doc().id;

    final playerName = _settingsController.playerName.value;
    final avatarNumber = _settingsController.playerAvatarNumber.value;
    final roomData = {
      'creatorUid': creatorUid,
      'managerUid': creatorUid,
      'title': title,
      'maxPlayers': maxPlayers,
      'state': 'open',
      'body': '',
      'matchMode': matchMode,
      'visibility': visibility,
      'randomizeSeats': randomizeSeats,
      'gameType': gameType,
      'quickMatch': quickMatch,
      'participants': [
        {
          'id': creatorUid,
          'name': playerName,
          'avatarNumber': avatarNumber,
        }
      ],
      'seats': [creatorUid],
      'createdAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    };

    await _firestore.collection(_collectionName).doc(docId).set(roomData);
    return docId;
  }

  Future<void> updateRoom({
    required String roomId,
    required Map<String, Object?> data,
  }) async {
    final updateData = {...data, 'updatedAt': FieldValue.serverTimestamp()};
    await _firestore.collection(_collectionName).doc(roomId).update(updateData);
  }

  Future<void> deleteRoom({required String roomId}) async {
    await _firestore.collection(_collectionName).doc(roomId).delete();
  }

  // --- Matching（docs/specs/room.md「配對：我該待哪間」） ---

  /// 開始配對：訂閱等待中的房間，依「我該待哪間」自動找房、搬家、開房。[wish] 為 null 是快速配對。
  void startMatching(GameType? wish) {
    _wish = wish;
    _matching = true;
    _lobbySubscription = _firestore
        .collection(_collectionName)
        .where('state', isEqualTo: 'open')
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Room.fromFirestore(doc)).toList())
        .listen((rooms) {
      _roomsController.add(rooms);
      _evaluateMatching();
    });
  }

  /// 離開等待：放棄還沒有結果的加入、離開自己在名單裡的房、停止訂閱。
  Future<void> leaveMatching() async {
    final uid = currentUserId;
    final pending = _pendingJoin;
    final roomIds = {
      if (_roomId != null) _roomId!,
      for (final r in _roomsController.valueOrNull ?? <Room>[])
        if (r.participants.any((p) => p.id == uid)) r.roomId,
    };
    _stopMatching();
    setRoomId(null);
    if (pending != null) await _cancelJoin(pending.roomId);
    for (final id in roomIds) {
      await leaveRoom(roomId: id);
    }
  }

  /// 等待畫面的「開始」：送 `start_game` 給目前房間的房主。
  Future<void> requestStart() async {
    final roomId = _roomId;
    if (roomId == null) return;
    await sendRequest(roomId: roomId, body: {'action': 'start_game'});
  }

  void _stopMatching() {
    _matching = false;
    _pendingJoin = null;
    _lobbySubscription?.cancel();
    _lobbySubscription = null;
  }

  /// 自己的房開打：停止配對，放棄還沒有結果的加入，離開其他名單。
  Future<void> _onMyRoomPlaying(Room room) async {
    final uid = currentUserId;
    final pending = _pendingJoin;
    final others = [
      for (final r in _roomsController.valueOrNull ?? <Room>[])
        if (r.roomId != room.roomId && r.participants.any((p) => p.id == uid)) r.roomId,
    ];
    _stopMatching();
    if (pending != null) await _cancelJoin(pending.roomId);
    for (final id in others) {
      if (_left.add(id)) await leaveRoom(roomId: id);
    }
  }

  Future<void> _evaluateMatching() async {
    if (_evaluating) {
      _evaluateAgain = true;
      return;
    }
    _evaluating = true;
    try {
      do {
        _evaluateAgain = false;
        await _evaluateOnce();
      } while (_evaluateAgain && _matching);
    } finally {
      _evaluating = false;
    }
  }

  Future<void> _evaluateOnce() async {
    final uid = currentUserId;
    if (!_matching || uid == null || !_roomsController.hasValue) return;
    final rooms = _roomsController.value;
    final now = DateTime.now();

    // 跳過的房在它有新的變動（或不見了）之後才再試
    _skipped.removeWhere((id, at) => rooms.firstWhereOrNull((r) => r.roomId == id)?.updatedAt != at);
    if (rooms.any((r) => r.participants.any((p) => p.id == uid))) _creating = false;

    // 目前的房從等待中的列表消失：可能是開打了，房間串流還沒通知
    final current = _roomId;
    if (current != null && rooms.every((r) => r.roomId != current) && await _adoptIfPlaying(current)) return;

    RoomDecision decide() =>
        decideRoom(uid: uid, wish: _wish, openRooms: rooms, now: now, skipped: _skipped.keys.toSet());
    var decision = decide();

    final pending = _pendingJoin;
    if (pending != null && decision.stay != pending.roomId) {
      final timedOut = now.difference(pending.since) > _joinTimeout;
      if (decision.join?.roomId == pending.roomId && !timedOut) return;
      _pendingJoin = null;
      if (timedOut) {
        _skipped[pending.roomId] = rooms.firstWhereOrNull((r) => r.roomId == pending.roomId)?.updatedAt;
      }
      if (await _adoptIfPlaying(pending.roomId)) return;
      await _cancelJoin(pending.roomId);
      decision = decide();
    } else if (pending != null) {
      _pendingJoin = null;
    }

    final stay = decision.stay;
    if (stay != null && _roomId != stay) setRoomId(stay);

    for (final id in decision.leave) {
      if (_left.add(id)) await leaveRoom(roomId: id);
    }

    final target = decision.join;
    if (target != null) {
      _left.remove(target.roomId);
      _pendingJoin = (roomId: target.roomId, since: now);
      await sendRequest(roomId: target.roomId, managerUid: target.managerUid, body: {
        'action': 'join',
        'name': _settingsController.playerName.value,
        'avatarNumber': _settingsController.playerAvatarNumber.value,
        'game': decision.game?.id,
      });
    } else if (decision.create && !_creating) {
      _creating = true;
      final game = decision.game ?? GameType.values[_random.nextInt(GameType.values.length)];
      await createRoom(
        title: 'Turn Based Game',
        maxPlayers: game.maxPlayers,
        matchMode: 'turn_based',
        visibility: 'public',
        randomizeSeats: true,
        gameType: game.id,
        quickMatch: decision.game == null,
      );
    }
  }

  /// 我的加入剛好湊滿而開打時，那間不在等待中的列表裡；讀一次文件確認，是的話改待在那間。
  Future<bool> _adoptIfPlaying(String roomId) async {
    final doc = await _firestore.collection(_collectionName).doc(roomId).get();
    if (!doc.exists) return false;
    final room = Room.fromFirestore(doc);
    if (room.state != 'playing' || room.participants.every((p) => p.id != currentUserId)) return false;
    if (_roomId != roomId) setRoomId(roomId);
    if (_matching) _onMyRoomPlaying(room);
    return true;
  }

  /// 放棄一筆加入：送 `leave`，房主依序處理後等於沒加入。
  Future<void> _cancelJoin(String roomId) async {
    final manager = _roomsController.valueOrNull?.firstWhereOrNull((r) => r.roomId == roomId)?.managerUid ??
        (await _firestore.collection(_collectionName).doc(roomId).get()).data()?['managerUid'] as String?;
    if (manager == null) return;
    await sendRequest(roomId: roomId, managerUid: manager, body: {'action': 'leave'});
  }

  /// 自己用 transaction 移出名單：是房主就交給下一位，最後一人就刪除房間。
  /// 不經過房主的請求，因為房主換人後，寄給舊房主的請求沒有人會處理。
  Future<void> leaveRoom({required String roomId}) async {
    final userId = currentUserId;
    if (userId == null) {
      throw Exception('User not authenticated.');
    }

    final roomRef = _firestore.collection(_collectionName).doc(roomId);
    await _firestore.runTransaction((transaction) async {
      final roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) return;
      final room = Room.fromFirestore(roomSnapshot);
      if (room.participants.every((p) => p.id != userId)) return;

      final others = room.participants.where((p) => p.id != userId).toList();
      if (others.isEmpty) {
        transaction.delete(roomRef);
        return;
      }
      transaction.update(roomRef, {
        'managerUid': room.managerUid == userId ? others.first.id : room.managerUid,
        'participants': others.map((p) => p.toJson()).toList(),
        'seats': others.map((p) => p.id).toList(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> endRoom({required String roomId}) async {
    final userId = currentUserId;
    if (userId == null) {
      throw Exception('User not authenticated.');
    }

    final roomDoc = await _firestore.collection(_collectionName).doc(roomId).get();
    if (!roomDoc.exists) return;
    final room = Room.fromFirestore(roomDoc);

    final otherParticipants = room.participants.where((p) => p.id != userId).toList();
    if (otherParticipants.isNotEmpty) {
      await sendRequest(roomId: roomId, body: {'action': 'end_room'});
    } else {
      await deleteRoom(roomId: roomId);
    }
  }

  // --- Manager Request Handling ---

  /// 房間請求由舊到新、一筆處理完才處理下一筆，見 docs/specs/room.md「房間請求」。
  void _managerRequestHandler(RoomState roomState) {
    final room = roomState.room;
    if (room == null || room.managerUid != currentUserId) return;

    final pending = roomState.requests
        .where((r) => _roomActions.contains(r.body['action']) && !_handledRequestIds.contains(r.requestId))
        .sorted(_byCreatedAt);
    for (final request in pending) {
      _handledRequestIds.add(request.requestId);
      _requestQueue = _requestQueue.then((_) => _handleRoomRequest(request)).catchError((Object _) {
        _handledRequestIds.remove(request.requestId); // 下次更新再處理
      });
    }
  }

  static int _byCreatedAt(RoomRequest a, RoomRequest b) {
    if (a.createdAt == null || b.createdAt == null) {
      return (a.createdAt == null ? 1 : 0) - (b.createdAt == null ? 1 : 0);
    }
    return a.createdAt!.compareTo(b.createdAt!);
  }

  Future<void> _handleRoomRequest(RoomRequest request) async {
    if (_endedRoomIds.contains(request.roomId)) return;
    switch (request.body['action']) {
      case 'join':
        await _approveJoinRequest(request);
      case 'leave':
        await _handleLeaveRequest(request);
      case 'start_game':
        await _handleStartRequest(request);
      case 'alive':
        if (!request.isLocal) await deleteRequest(roomId: request.roomId, requestId: request.requestId);
      case 'end_room':
        _endedRoomIds.add(request.roomId);
        await deleteRoom(roomId: request.roomId);
        // Also attempt to delete the request, though it might not exist if it was a local loopback.
        if (!request.isLocal) await deleteRequest(roomId: request.roomId, requestId: request.requestId);
    }
  }

  Future<void> _handleStartRequest(RoomRequest request) async {
    final roomRef = _firestore.collection(_collectionName).doc(request.roomId);
    final requestRef = roomRef.collection('requests').doc(request.requestId);

    await _firestore.runTransaction((transaction) async {
      final roomSnapshot = await transaction.get(roomRef);
      if (roomSnapshot.exists && Room.fromFirestore(roomSnapshot).state == 'open') {
        transaction.update(roomRef, {'state': 'playing', 'updatedAt': FieldValue.serverTimestamp()});
      }
      if (!request.isLocal) transaction.delete(requestRef);
    });
  }

  Future<void> _approveJoinRequest(RoomRequest request) async {
    final roomRef = _firestore.collection(_collectionName).doc(request.roomId);
    final requestRef = roomRef.collection('requests').doc(request.requestId);

    await _firestore.runTransaction((transaction) async {
      final roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) return;

      final room = Room.fromFirestore(roomSnapshot);
      final player = ParticipantInfo(
        id: request.participantId,
        name: request.body['name'] as String? ?? '',
        avatarNumber: request.body['avatarNumber'] as int? ?? 1,
      );
      final admitted = admitJoin(room, player, GameType.fromId(request.body['game'] as String?));

      // 拒絕不寫回應：送出者從等待中的列表看出結果
      if (admitted != null && !identical(admitted, room)) {
        transaction.update(roomRef, {
          'participants': admitted.participants.map((p) => p.toJson()).toList(),
          'seats': admitted.seats,
          'gameType': admitted.gameType,
          'quickMatch': admitted.quickMatch,
          'maxPlayers': admitted.maxPlayers,
          'state': admitted.state,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      // Local requests are not persisted, so they shouldn't trigger Firestore deletions.
      if (request.isLocal) return;
      transaction.delete(requestRef);
    });
  }

  Future<void> _handleLeaveRequest(RoomRequest request) async {
    final roomRef = _firestore.collection(_collectionName).doc(request.roomId);
    final requestRef = roomRef.collection('requests').doc(request.requestId);

    await _firestore.runTransaction((transaction) async {
      final roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) {
        transaction.delete(requestRef);
        return;
      }
      final room = Room.fromFirestore(roomSnapshot);
      final participantsToRemove =
          room.participants.where((p) => p.id == request.participantId).toList();

      if (participantsToRemove.isNotEmpty) {
        transaction.update(roomRef, {
          'participants': FieldValue.arrayRemove([participantsToRemove.first.toJson()]),
          'seats': FieldValue.arrayRemove([request.participantId]),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      // Local requests are not persisted, so they shouldn't trigger Firestore deletions.
      if (request.isLocal) return;
      transaction.delete(requestRef);
    });
  }

  void _handleManagerTakeover(Room room) {
    final currentUserId = this.currentUserId;
    if (room.updatedAt == null) return;
    if (currentUserId == null) return;

    if (room.managerUid == currentUserId) return;

    final sinceUpdate = DateTime.now().difference(room.updatedAt!.toDate());
    if (sinceUpdate <= _aliveTime) return;

    if (room.participants.length < 2) return;

    final successors = room.participants.where((p) => p.id != room.managerUid).map((p) => p.id).toList();
    final mySuccessorRank = successors.indexOf(currentUserId);

    if (mySuccessorRank < 0) return;

    final takeoverDelay = _aliveTime + (_managerTakeoverTimeout * mySuccessorRank);

    final timeSinceManagerLost = DateTime.now().difference(room.updatedAt!.toDate());
    if (timeSinceManagerLost >= takeoverDelay) {
      _attemptToBecomeManager(room);
    }
  }

  Future<void> _attemptToBecomeManager(Room room) async {
    final currentUserId = this.currentUserId;
    if (currentUserId == null) return;

    await _firestore.runTransaction((transaction) async {
      final roomRef = _firestore.collection(_collectionName).doc(room.roomId);
      final freshRoomSnapshot = await transaction.get(roomRef);
      if (!freshRoomSnapshot.exists) return;

      final freshRoom = Room.fromFirestore(freshRoomSnapshot);

      if (freshRoom.managerUid == room.managerUid) {
        transaction.update(roomRef, {
          'managerUid': currentUserId,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  // --- Private Firestore Streams ---

  Stream<Room?> _roomStream({required String roomId}) {
    return _firestore
        .collection(_collectionName)
        .doc(roomId)
        .snapshots()
        .map((doc) => doc.exists ? Room.fromFirestore(doc) : null);
  }

  Stream<List<RoomRequest>> _getRequestsStream({required String roomId}) {
    return _firestore
        .collection(_collectionName)
        .doc(roomId)
        .collection('requests')
        .where('managerUid', isEqualTo: currentUserId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => RoomRequest.fromFirestore(doc).copyWith(roomId: roomId))
            .toList());
  }

  Stream<List<RoomResponse>> _getResponsesStream({required String roomId}) {
    return _firestore
        .collection(_collectionName)
        .doc(roomId)
        .collection('responses')
        .where('participantId', isEqualTo: currentUserId)
        .orderBy('createdAt', descending: true)
        .snapshots()
        .map((snapshot) => snapshot.docs
            .map((doc) => RoomResponse.fromFirestore(doc).copyWith(roomId: roomId))
            .toList());
  }

  // --- Request / Response CRUD ---

  bool _isCurrentUserTheManager() {
    final userId = currentUserId;
    final room = _roomStateController.value?.room;
    return userId != null && room != null && room.managerUid == userId;
  }

  Future<String> sendRequest({
    required String roomId,
    String? managerUid,
    required Map<String, dynamic> body,
  }) async {
    final participantId = currentUserId;
    if (participantId == null) {
      throw Exception('User not authenticated.');
    }

    final targetManagerUid = managerUid ?? _roomStateController.value?.room?.managerUid;

    if (targetManagerUid == null) {
      // In case we don't have a managerUid (e.g., joining blindly, though matchRoom provides it),
      // we might need to fetch the room, but to keep it simple and strictly follow requirements,
      // we'll assume it's provided or available in state.
      // If we are here, it means we probably can't optimize the stream efficiently without it.
      // However, for robust code, let's allow it but warn or fail if strict.
      // For now, let's proceed. If null, queries filtering by managerUid won't find it.
      throw Exception('targetManagerUid isEmpty.');
    }

    // Optimization: If current user is the manager, bypass Firestore write for self-requests.
    // This reduces latency and write costs.
    if (_isCurrentUserTheManager() && roomId == _roomStateController.value?.room?.roomId) {
      final request = RoomRequest(
        requestId: 'localRequest_${Uuid().v4()}',
        roomId: roomId,
        participantId: participantId,
        managerUid: participantId, // Self is manager
        body: body,
        createdAt: Timestamp.now(),
        isLocal: true, // Mark as local request
      );

      final currentState = _roomStateController.value;
      if (currentState != null) {
        final newRequests = List<RoomRequest>.from(currentState.requests)..insert(0, request);
        final newState = currentState.copyWith(requests: newRequests);
        
        // Trigger the handler directly with the updated state
        _handleRoomStateStream(newState);
      }
      return '';
    }

    final ref = _firestore.collection(_collectionName).doc(roomId).collection('requests').doc();
    await ref.set({
      'requestId': ref.id,
      'roomId': roomId, 
      'participantId': participantId,
      'managerUid': targetManagerUid, // <--- Added managerUid
      'body': body,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
  }

  Future<void> requestToJoinRoom({required String roomId}) async {
    final playerName = _settingsController.playerName.value;
    final avatarNumber = _settingsController.playerAvatarNumber.value;
    // Note: requestToJoinRoom usually doesn't know managerUid if called in isolation.
    // Ideally matchRoom calls sendRequest directly.
    // If we must use this, we might need to fetch the room first.
    // But based on usage, it seems this might be a legacy helper or specific use case.
    // Let's leave it as is, but it might fail the 'managerUid' requirement if not passed.
    // The spec updated matchRoom to call sendRequest directly.
    await sendRequest(roomId: roomId, body: {
      'action': 'join',
      'name': playerName,
      'avatarNumber': avatarNumber,
    });
  }

  Future<void> sendAlivePing({required String roomId}) async {
    await sendRequest(roomId: roomId, body: {'action': 'alive'});
  }

  Future<void> deleteRequest({
    required String roomId,
    required String requestId,
  }) async {
    await _firestore
        .collection(_collectionName)
        .doc(roomId)
        .collection('requests')
        .doc(requestId)
        .delete();
  }

  Future<void> deleteResponse({
    required String roomId,
    required String responseId,
  }) async {
    await _firestore
        .collection(_collectionName)
        .doc(roomId)
        .collection('responses')
        .doc(responseId)
        .delete();
  }
}

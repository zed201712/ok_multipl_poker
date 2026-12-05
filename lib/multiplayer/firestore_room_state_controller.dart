import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:rxdart/rxdart.dart';
import 'package:uuid/uuid.dart';
import '../entities/room.dart';
import '../entities/room_request.dart';
import '../entities/room_response.dart';
import '../entities/room_state.dart';
import '../settings/settings.dart';

/// Manages all Firestore operations related to room state, requests, and responses.
class FirestoreRoomStateController {
  final FirebaseFirestore _firestore;
  final FirebaseAuth _auth;
  final String _collectionName;
  final SettingsController _settingsController;

  /// Defines how long a room is considered active without an update.
  static const Duration _aliveTime = Duration(seconds: 30);

  // Grace period between each participant's attempt to take over the manager role.
  static const Duration _managerTakeoverTimeout = Duration(seconds: 3);

  // Stream controllers for exposing streams to the UI
  final _roomsController = BehaviorSubject<List<Room>>();
  final _roomStateController = BehaviorSubject<RoomState?>.seeded(null);
  final _userIdController = BehaviorSubject<String?>.seeded(null);

  // Internal subscriptions to Firestore streams
  StreamSubscription<List<Room>>? _roomsSubscription;
  StreamSubscription<RoomState>? _roomStateSubscription;
  StreamSubscription? _dutiesSubscription;

  FirestoreRoomStateController(this._firestore, this._auth, this._collectionName, this._settingsController) {
    _initializeUser();
  }

  // --- Public Streams & Properties ---

  ValueStream<List<Room>> get roomsStream => _roomsController.stream;
  ValueStream<RoomState?> get roomStateStream => _roomStateController.stream;
  ValueStream<String?> get userIdStream => _userIdController.stream;
  String? get currentUserId => _userIdController.value;
  String get collectionName => _collectionName;

  // --- Public Methods ---

  Future<void> _initializeUser() async {
    await _signInAnonymously();
    _listenToRooms();

    // Add a periodic check to ensure manager duties are performed reliably.
    _dutiesSubscription = Stream.periodic(const Duration(seconds: 5)).listen((_) {
      if (_roomsController.hasValue) {
        _performManagerDuties(_roomsController.value);
      }
    });
  }

  Future<void> _signInAnonymously() async {
    User? user = _auth.currentUser;
    user ??= (await _auth.signInAnonymously()).user;
    _userIdController.add(user?.uid);
  }

  void setRoomId(String? roomId) {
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
    if (roomState.room != null) {
      _handleManagerTakeover(roomState.room!);
    }
  }

  void dispose() {
    _roomsSubscription?.cancel();
    _roomStateSubscription?.cancel();
    _dutiesSubscription?.cancel();
    _roomsController.close();
    _roomStateController.close();
    _userIdController.close();
  }

  // --- Room Lifecycle & Management ---

  void _listenToRooms() {
    _roomsSubscription = _firestore
        .collection(_collectionName)
        .snapshots()
        .map((snapshot) => snapshot.docs.map((doc) => Room.fromFirestore(doc)).toList())
        .listen((rooms) {
      _roomsController.add(rooms);
      // Perform duties immediately on change for responsiveness.
      _performManagerDuties(rooms);
    });
  }

  void _performManagerDuties(List<Room> rooms) {
    if (currentUserId == null) return;

    for (final room in rooms) {
      if (room.managerUid == currentUserId && room.updatedAt != null) {
        final sinceUpdate = DateTime.now().difference(room.updatedAt!.toDate());

        if (sinceUpdate > _aliveTime) {
          deleteRoom(roomId: room.roomId);
        } else if (sinceUpdate.inSeconds > _aliveTime.inSeconds * 0.5) {
          updateRoom(roomId: room.roomId, data: {});
        }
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

  Future<String> matchRoom({
    required String title,
    required int maxPlayers,
    required String matchMode,
    required String visibility,
    required bool randomizeSeats,
  }) async {
    await _signInAnonymously();
    if (currentUserId == null) {
      throw Exception('User not authenticated.');
    }

    final querySnapshot = await _firestore
        .collection(_collectionName)
        .where('state', isEqualTo: 'open')
        .where('visibility', isEqualTo: 'public')
        .get();

    final availableRooms = querySnapshot.docs.where((doc) {
      final room = Room.fromFirestore(doc);
      if (room.updatedAt == null) return true;
      final isActive = DateTime.now().difference(room.updatedAt!.toDate()) <= _aliveTime;
      return isActive && room.participants.length < room.maxPlayers;
    }).toList();
    final myActiveRooms = querySnapshot.docs.where((doc) {
      final room = Room.fromFirestore(doc);
      if (room.updatedAt == null) return true;
      final isActive = DateTime.now().difference(room.updatedAt!.toDate()) <= _aliveTime;
      return isActive && room.participants.any((p) => p.id == currentUserId);
    }).toList();

    //resume
    if (myActiveRooms.firstOrNull != null) {
      final roomToJoin = Room.fromFirestore(myActiveRooms.first);
      setRoomId(roomToJoin.roomId);
      return roomToJoin.roomId;
    }
    else if (availableRooms.isNotEmpty) {
      final roomToJoin = Room.fromFirestore(availableRooms.first);
      final playerName = _settingsController.playerName.value;
      final avatarNumber = _settingsController.playerAvatarNumber.value;
      await sendRequest(roomId: roomToJoin.roomId, managerUid: roomToJoin.managerUid, body: {
        'action': 'join',
        'name': playerName,
        'avatarNumber': avatarNumber,
      });
      setRoomId(roomToJoin.roomId);
      return roomToJoin.roomId;
    } else {
      String roomId = await createRoom(
          title: title, maxPlayers: maxPlayers, matchMode: matchMode, visibility: visibility, randomizeSeats: randomizeSeats);
      setRoomId(roomId);
      return roomId;
    }
  }

  Future<void> leaveRoom({required String roomId}) async {
    final userId = currentUserId;
    if (userId == null) {
      throw Exception('User not authenticated.');
    }

    final roomDoc = await _firestore.collection(_collectionName).doc(roomId).get();
    if (!roomDoc.exists) return;
    final room = Room.fromFirestore(roomDoc);

    if (room.managerUid == userId) {
      final otherParticipants = room.participants.where((p) => p.id != userId).toList();
      if (otherParticipants.isNotEmpty) {
        await handoverRoomManager(roomId: roomId);
      } else {
        await deleteRoom(roomId: roomId);
      }
    } else {
      await sendRequest(roomId: roomId, managerUid: room.managerUid, body: {'action': 'leave'});
    }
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

  Future<void> handoverRoomManager({required String roomId}) async {
    final currentUserId = this.currentUserId;
    if (currentUserId == null) {
      throw Exception('User not authenticated.');
    }

    await _firestore.runTransaction((transaction) async {
      final roomRef = _firestore.collection(_collectionName).doc(roomId);
      final roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) {
        throw Exception('Room not found.');
      }

      final room = Room.fromFirestore(roomSnapshot);

      if (room.managerUid != currentUserId) {
        throw Exception('Only the manager can handover the room management.');
      }

      if (room.participants.length < 2) {
        // No one to handover to
        return;
      }

      final newManagerId = room.participants.firstWhere((p) => p.id != currentUserId).id;
      final self = room.participants.firstWhere((p) => p.id == currentUserId);

      // 交接同時移出自己：離開的房主已停止監聽，不能再靠 leave 請求移除自己
      transaction.update(roomRef, {
        'managerUid': newManagerId,
        'participants': FieldValue.arrayRemove([self.toJson()]),
        'seats': FieldValue.arrayRemove([currentUserId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  // --- Manager Request Handling ---

  void _managerRequestHandler(RoomState roomState) {
    final room = roomState.room;
    if (room == null || room.managerUid != currentUserId) return;

    for (final request in roomState.requests) {
      final action = request.body['action'];
      if (action == 'join') {
        _approveJoinRequest(request);
      } else if (action == 'leave') {
        _handleLeaveRequest(request);
      } else if (action == 'alive') {
        if (!request.isLocal) deleteRequest(roomId: room.roomId, requestId: request.requestId);
      } else if (action == 'end_room') {
        deleteRoom(roomId: room.roomId);
        // Also attempt to delete the request, though it might not exist if it was a local loopback.
        if (!request.isLocal) deleteRequest(roomId: room.roomId, requestId: request.requestId);
        break;
      }
    }
  }

  Future<void> _approveJoinRequest(RoomRequest request) async {
    final roomRef = _firestore.collection(_collectionName).doc(request.roomId);
    final requestRef = roomRef.collection('requests').doc(request.requestId);

    await _firestore.runTransaction((transaction) async {
      final roomSnapshot = await transaction.get(roomRef);
      if (!roomSnapshot.exists) return;

      final room = Room.fromFirestore(roomSnapshot);

      if (room.participants.any((p) => p.id == request.participantId)) {
        transaction.delete(requestRef);
        return;
      }

      if (room.participants.length >= room.maxPlayers) {
        await sendResponse(
          roomId: room.roomId,
          requestId: request.requestId,
          body: {'status': 'denied', 'reason': 'room_full'},
        );
        transaction.delete(requestRef);
        return;
      }

      final newParticipant = {
        'id': request.participantId,
        'name': request.body['name'] ?? '',
        'avatarNumber': request.body['avatarNumber'] ?? '1',
      };

      transaction.update(roomRef, {
        'participants': FieldValue.arrayUnion([newParticipant]),
        'seats': FieldValue.arrayUnion([request.participantId]),
        'updatedAt': FieldValue.serverTimestamp(),
      });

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

  Future<String> sendResponse({
    required String roomId,
    required String requestId,
    required Map<String, dynamic> body,
  }) async {
    final participantId = currentUserId;
    if (participantId == null) {
      throw Exception('User not authenticated.');
    }
    final ref = _firestore.collection(_collectionName).doc(roomId).collection('responses').doc();
    await ref.set({
      'requestId': requestId,
      'responseId': ref.id,
      'roomId': roomId,
      'participantId': participantId,
      'body': body,
      'createdAt': FieldValue.serverTimestamp(),
    });
    return ref.id;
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

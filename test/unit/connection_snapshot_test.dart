import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/room_request.dart';
import 'package:ok_multipl_poker/entities/room_state.dart';

Room _room({String id = 'r1', String manager = 'me', int maxPlayers = 4, String body = '{"x":1}'}) => Room(
  roomId: id,
  creatorUid: manager,
  managerUid: manager,
  title: 't',
  maxPlayers: maxPlayers,
  state: 'open',
  body: body,
  matchMode: 'turn_based',
  visibility: 'public',
  randomizeSeats: true,
  participants: [ParticipantInfo(id: 'me', name: 'Me', avatarNumber: 1)],
);

void main() {
  group('flattenJson', () {
    test('巢狀物件用 . 連接、清單用 [索引]', () {
      final flat = flattenJson({
        'a': 1,
        'b': {
          'c': 'x',
          'd': [true, null],
        },
      });
      expect(flat, {'a': '1', 'b.c': 'x', 'b.d[0]': 'true', 'b.d[1]': 'null'});
    });

    test('空的清單與物件保留成一個欄位', () {
      expect(flattenJson({'cards': [], 'm': {}}), {'cards': '[]', 'm': '{}'});
    });

    test('Timestamp 顯示為本機時間 HH:mm:ss', () {
      final ts = Timestamp.fromDate(DateTime(2026, 12, 5, 9, 3, 41));
      expect(flattenJson({'updatedAt': ts}), {'updatedAt': '09:03:41'});
    });
  });

  group('buildConnectionSnapshot', () {
    test('六個區塊依序出現，沒有資料的區塊是空的', () {
      final snap = buildConnectionSnapshot(uid: 'me', collection: 'sevens_rooms');
      expect(snap.sections.keys, ['連線', '房間文件', '遊戲狀態', 'requests', 'responses', '等待中的房間']);
      expect(snap.sections['連線'], {'uid': 'me', '集合': 'sevens_rooms', '房間': '無', '房主': '—'});
      expect(snap.sections['房間文件'], isEmpty);
      expect(snap.sections['遊戲狀態'], isEmpty);
    });

    test('房間文件與等待中的房間不含 body；遊戲狀態來自解開的狀態', () {
      final snap = buildConnectionSnapshot(
        uid: 'me',
        collection: 'sevens_rooms',
        roomState: RoomState(room: _room()),
        rooms: [
          _room(),
          _room(id: 'r2', manager: 'other'),
        ],
        gameState: {
          'gameStatus': 'playing',
          'customState': {'n': 2},
        },
      );
      expect(snap.sections['連線']!['房間'], 'r1');
      expect(snap.sections['連線']!['房主'], '是');
      expect(snap.sections['房間文件']!['maxPlayers'], '4');
      expect(snap.sections['房間文件']!['participants[0].name'], 'Me');
      expect(snap.sections['房間文件']!.keys.where((k) => k.startsWith('body')), isEmpty);
      expect(snap.sections['等待中的房間']!['r2.managerUid'], 'other');
      expect(snap.sections['等待中的房間']!.keys.where((k) => k.contains('.body')), isEmpty);
      expect(snap.sections['遊戲狀態'], {'gameStatus': 'playing', 'customState.n': '2'});
    });

    test('requests 以請求 id 分組', () {
      final snap = buildConnectionSnapshot(
        uid: 'me',
        collection: 'c',
        roomState: RoomState(
          room: _room(manager: 'other'),
          requests: [
            RoomRequest(
              requestId: 'q1',
              participantId: 'p',
              managerUid: 'me',
              body: {'action': 'join'},
              createdAt: null,
            ),
          ],
        ),
      );
      expect(snap.sections['連線']!['房主'], '否');
      expect(snap.sections['requests']!['q1.body.action'], 'join');
    });
  });

  group('diffSnapshots', () {
    ConnectionSnapshot snap(Map<String, String> room) => ConnectionSnapshot({'房間文件': room});

    test('沒有上一次時沒有變動', () {
      expect(diffSnapshots(null, snap({'a': '1'})), isEmpty);
    });

    test('值改變記下舊值、新增的舊值是 null、消失的標成 removed，沒變的不列', () {
      final changes = diffSnapshots(snap({'a': '1', 'b': '2', 'c': '3'}), snap({'a': '9', 'b': '2', 'd': '4'}));
      final room = changes['房間文件']!;
      expect(room.keys.toSet(), {'a', 'c', 'd'});
      expect(room['a']!.oldValue, '1');
      expect(room['a']!.removed, isFalse);
      expect(room['d']!.oldValue, isNull);
      expect(room['c']!.removed, isTrue);
      expect(room['c']!.oldValue, '3');
    });
  });
}

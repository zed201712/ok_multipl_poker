import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/multiplayer/matchmaking.dart';

/// 規則見 docs/specs/room.md「配對：我該待哪間」「房主判斷加入」。
final now = DateTime(2026, 12, 5, 12);

Room room(
  String id, {
  GameType game = GameType.bigTwo,
  bool quick = false,
  List<String> players = const ['x'],
  String state = 'open',
  DateTime? updatedAt,
  String? gameTypeId,
}) =>
    Room(
      roomId: id,
      creatorUid: players.first,
      managerUid: players.first,
      title: 'Turn Based Game',
      maxPlayers: game.maxPlayers,
      state: state,
      body: '',
      matchMode: 'turn_based',
      visibility: 'public',
      randomizeSeats: true,
      gameType: gameTypeId ?? game.id,
      quickMatch: quick,
      participants: [for (final p in players) ParticipantInfo(id: p, name: p, avatarNumber: 1)],
      updatedAt: Timestamp.fromDate(updatedAt ?? now),
    );

RoomDecision decide(String uid, GameType? wish, List<Room> rooms, {Set<String> skipped = const {}}) =>
    decideRoom(uid: uid, wish: wish, openRooms: rooms, now: now, skipped: skipped);

ParticipantInfo player(String id) => ParticipantInfo(id: id, name: id, avatarNumber: 1);

void main() {
  group('排序', () {
    test('指定遊戲房 > 快速配對房，即使快速房人多、房號大', () {
      expect(compareRank(room('a'), room('z', quick: true, players: ['1', '2'])), greaterThan(0));
    });
    test('同類比人數', () {
      expect(compareRank(room('a', players: ['1', '2']), room('z')), greaterThan(0));
    });
    test('同類同人數比房號', () {
      expect(compareRank(room('a9'), room('3f')), greaterThan(0));
    });
  });

  group('沒有房可去', () {
    test('按大老二、沒有任何房 → 開大老二房', () {
      final d = decide('me', GameType.bigTwo, []);
      expect(d.create, isTrue);
      expect(d.game, GameType.bigTwo);
    });
    test('快速配對、沒有任何房 → 開快速房（遊戲由控制器隨機）', () {
      final d = decide('me', null, []);
      expect(d.create, isTrue);
      expect(d.game, isNull);
    });
    test('按大老二只看到 99 的指定房 → 不相容，自己開', () {
      expect(decide('me', GameType.bigTwo, [room('r', game: GameType.poker99)]).create, isTrue);
    });
    test('滿的房不是候選', () {
      expect(decide('me', GameType.bigTwo, [room('r', players: ['1', '2', '3', '4'])]).create, isTrue);
    });
    test('超過 30 秒沒更新的房當作不存在', () {
      final stale = room('r', updatedAt: now.subtract(const Duration(seconds: 31)));
      expect(decide('me', GameType.bigTwo, [stale]).create, isTrue);
    });
    test('不認得的遊戲種類（例如 demo 的房）不看', () {
      expect(decide('me', null, [room('r', gameTypeId: '')]).create, isTrue);
    });
    test('暫時跳過的房不是候選', () {
      expect(decide('me', GameType.bigTwo, [room('r')], skipped: {'r'}).create, isTrue);
    });
  });

  group('找房', () {
    test('按大老二：大老二房有空位 → 加入', () {
      expect(decide('me', GameType.bigTwo, [room('r')]).join?.roomId, 'r');
    });
    test('按大老二：大老二房與快速房都在 → 加入大老二房', () {
      final d = decide('me', GameType.bigTwo, [room('q', quick: true, players: ['1', '2']), room('b')]);
      expect(d.join?.roomId, 'b');
    });
    test('按大老二：只有快速房 2 人 → 加入快速房，請求帶大老二（決定 1）', () {
      final d = decide('me', GameType.bigTwo, [room('q', game: GameType.poker99, quick: true, players: ['1', '2'])]);
      expect(d.join?.roomId, 'q');
      expect(d.game, GameType.bigTwo);
    });
    test('按大老二：99 快速房已 4 人 → 改成大老二會超員，自己開', () {
      final q = room('q', game: GameType.poker99, quick: true, players: ['1', '2', '3', '4']);
      expect(decide('me', GameType.bigTwo, [q]).create, isTrue);
    });
    test('快速配對：快速房與接龍房都在 → 加入接龍房', () {
      final d = decide('me', null, [room('q', quick: true, players: ['1', '2']), room('s', game: GameType.sevens)]);
      expect(d.join?.roomId, 's');
    });
  });

  group('同時開房（撞完的資料）', () {
    test('ex2：兩間單人快速房 → 房號小的搬，房號大的不動', () {
      final rooms = [room('3f', quick: true, players: ['A']), room('a9', quick: true, players: ['B'])];
      expect(decide('A', null, rooms).join?.roomId, 'a9');
      expect(decide('A', null, rooms).leave, isEmpty, reason: '核准前先留著原房');
      expect(decide('A', null, rooms).stay, '3f', reason: '核准前待在原房');
      expect(decide('B', null, rooms).stay, 'a9');
    });
    test('ex3：快速房 1 人＋大老二房 1 人 → 快速房的人搬，即使它房號大', () {
      final rooms = [room('z', quick: true, players: ['A']), room('a', players: ['B'])];
      expect(decide('A', null, rooms).join?.roomId, 'a');
      expect(decide('B', GameType.bigTwo, rooms).stay, 'a');
    });
    test('ex1 同時版：快速房 2 人＋大老二房 1 人 → 快速房的人搬', () {
      final rooms = [room('q', quick: true, players: ['甲', '乙']), room('b', players: ['丙'])];
      expect(decide('甲', null, rooms).join?.roomId, 'b');
      expect(decide('乙', null, rooms).join?.roomId, 'b');
      expect(decide('丙', GameType.bigTwo, rooms).stay, 'b');
    });
    test('單人房看到同類的多人房 → 單人房的人搬，即使自己房號大', () {
      final rooms = [room('a', players: ['1', '2']), room('z', players: ['me'])];
      expect(decide('me', GameType.bigTwo, rooms).join?.roomId, 'a');
    });
    test('#6：A 看到 B、B 還沒看到 A → A 搬；B 之後看到 A 也不動', () {
      final a = room('3f', quick: true, players: ['A']);
      final b = room('a9', quick: true, players: ['B']);
      expect(decide('A', null, [a, b]).join?.roomId, 'a9');
      expect(decide('B', null, [b]).stay, 'a9');
      expect(decide('B', null, [a, b]).stay, 'a9');
    });
    test('#7：三間同時開 → A、B 都直接去最高的 C', () {
      final rooms = [
        room('12', quick: true, players: ['A']),
        room('5c', quick: true, players: ['B']),
        room('e1', quick: true, players: ['C']),
      ];
      expect(decide('A', null, rooms).join?.roomId, 'e1');
      expect(decide('B', null, rooms).join?.roomId, 'e1');
      expect(decide('C', null, rooms).stay, 'e1');
    });
    test('核准後同時在兩間的名單裡 → 待在高的那間，離開低的', () {
      final rooms = [room('3f', quick: true, players: ['A']), room('a9', quick: true, players: ['B', 'A'])];
      final d = decide('A', null, rooms);
      expect(d.stay, 'a9');
      expect(d.leave, ['3f']);
    });
  });

  group('我能接受的房', () {
    test('#9：之前在 99 房，現在按大老二 → 離開 99 房，自己開大老二房', () {
      final d = decide('me', GameType.bigTwo, [room('old', game: GameType.poker99, players: ['me', 'x'])]);
      expect(d.create, isTrue);
      expect(d.leave, ['old']);
    });
    test('#9：之前在 99 房，現在按大老二、有大老二房 → 加入它並離開 99 房', () {
      final d = decide('me', GameType.bigTwo, [room('old', game: GameType.poker99, players: ['me']), room('b')]);
      expect(d.join?.roomId, 'b');
      expect(d.leave, ['old']);
    });
    test('快速配對時之前在 99 房 → 任何房都能接受，留在原房', () {
      expect(decide('me', null, [room('old', game: GameType.poker99, players: ['me', 'x'])]).stay, 'old');
    });
    test('按大老二卻還在快速房的名單裡 → 離開它', () {
      final d = decide('me', GameType.bigTwo, [room('q', quick: true, players: ['me', 'x'])]);
      expect(d.leave, ['q']);
    });
    test('快速配對的人進了大老二房 → 不會被人更多的接龍房拉走', () {
      final rooms = [room('b', players: ['me', 'x']), room('s', game: GameType.sevens, players: ['1', '2', '3'])];
      expect(decide('me', null, rooms).stay, 'b');
    });
    test('不是 open 的房不看（開打後就不算等待中）', () {
      expect(decide('me', GameType.bigTwo, [room('r', state: 'playing')]).create, isTrue);
    });
  });

  group('房主判斷加入', () {
    test('已在名單裡 → 房間不變', () {
      final r = room('r', players: ['me']);
      expect(identical(admitJoin(r, player('me'), GameType.bigTwo), r), isTrue);
    });
    test('房間已開打 → 拒絕', () {
      expect(admitJoin(room('r', state: 'playing'), player('me'), GameType.bigTwo), isNull);
    });
    test('快速配對加入有空位的房 → 加入', () {
      final r = admitJoin(room('r', game: GameType.sevens), player('me'), null)!;
      expect(r.participants.map((p) => p.id), ['x', 'me']);
      expect(r.state, 'open');
    });
    test('滿了 → 拒絕', () {
      expect(admitJoin(room('r', players: ['1', '2', '3', '4']), player('me'), GameType.bigTwo), isNull);
    });
    test('遊戲不同的指定房 → 拒絕', () {
      expect(admitJoin(room('r'), player('me'), GameType.sevens), isNull);
    });
    test('大老二玩家加入 99 快速房 → 房間改成大老二指定房，上限 4', () {
      final r = admitJoin(room('q', game: GameType.poker99, quick: true, players: ['1', '2']), player('me'), GameType.bigTwo)!;
      expect(r.gameType, 'big_two');
      expect(r.quickMatch, isFalse);
      expect(r.maxPlayers, 4);
      expect(r.participants.length, 3);
    });
    test('99 快速房 4 人，大老二玩家加入 → 超員，拒絕', () {
      final q = room('q', game: GameType.poker99, quick: true, players: ['1', '2', '3', '4']);
      expect(admitJoin(q, player('me'), GameType.bigTwo), isNull);
    });
    test('加入後剛好滿 → 同時開打', () {
      final r = admitJoin(room('r', players: ['1', '2', '3']), player('me'), GameType.bigTwo)!;
      expect(r.state, 'playing');
    });
    test('大老二與接龍玩家同時加入同一間快速房：先到的改遊戲，後到的被拒（兩種順序）', () {
      final q = room('q', game: GameType.poker99, quick: true, players: ['1']);
      final bigTwoFirst = admitJoin(q, player('b'), GameType.bigTwo)!;
      expect(admitJoin(bigTwoFirst, player('s'), GameType.sevens), isNull);
      final sevensFirst = admitJoin(q, player('s'), GameType.sevens)!;
      expect(sevensFirst.gameType, 'sevens');
      expect(admitJoin(sevensFirst, player('b'), GameType.bigTwo), isNull);
    });
    test('決定 2：99 快速房的人陸續加入大老二單人房 → 核准 3 人後開打，第 4 人被拒', () {
      var r = room('b', players: ['己']);
      for (final p in ['甲', '乙', '丙']) {
        r = admitJoin(r, player(p), null)!;
      }
      expect(r.state, 'playing');
      expect(admitJoin(r, player('丁'), null), isNull);
    });
  });
}

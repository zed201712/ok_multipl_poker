import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:ok_multipl_poker/firestore_log/firestore_log.dart';

/// docs/specs/firestore-log.md
void main() {
  late FirestoreLog log;
  final firestoreLogger = Logger(FirestoreLog.loggerName);

  tearDown(() => log.dispose());

  void room(Map<String, dynamic>? data, {String path = 'rooms/r1'}) =>
      firestoreLogger.info(FirestoreSnapshotLog.document('room', path, data));

  void requests(Map<String, Map<String, dynamic>> docs) =>
      firestoreLogger.info(FirestoreSnapshotLog.query('requests', 'rooms/r1/requests', docs));

  /// 匯出後去掉標頭與每行開頭的時間。
  Future<List<String>> body() async {
    await Future<void>.delayed(Duration.zero);
    final lines = log.export(appVersion: '1', platform: 'iOS', now: DateTime(2026)).trimRight().split('\n');
    final start = lines.indexWhere((l) => l.startsWith('first: ')) + 1;
    return [for (final l in lines.skip(start)) l.startsWith('  ') ? l : l.substring(13)];
  }

  test('時間格式：標頭含日期、毫秒與時區；每行只有時分秒毫秒', () {
    log = FirestoreLog();
    final t = DateTime(2026, 12, 6, 4, 3, 1, 7);
    final offset = t.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final h = offset.inHours.abs().toString().padLeft(2, '0');
    final m = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    expect(formatLogTime(t), '2026-12-06 04:03:01.007$sign$h:$m');
    expect(formatLogClock(t), '04:03:01.007');
  });

  test('只收 firestore logger 的紀錄', () async {
    log = FirestoreLog();
    firestoreLogger.info('a');
    Logger('other').info('b');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.map((r) => r.message), ['a']);
  });

  test('上限預設 1000 筆', () {
    log = FirestoreLog();
    expect(log.capacity, 1000);
  });

  test('超過上限丟掉最舊的，export 寫出丟掉的筆數', () async {
    log = FirestoreLog(capacity: 2);
    firestoreLogger.info('1');
    firestoreLogger.info('2');
    firestoreLogger.info('3');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.map((r) => r.message), ['2', '3']);
    final text = log.export(appVersion: '0.0.1+1', platform: 'iOS', uid: 'u1', now: DateTime(2026, 12, 6));
    expect(text, contains('entries: 2 (oldest dropped: 1)'));
  });

  test('最多保留 2 場：第 3 場開始時丟掉第 2 新的場次標記之前的紀錄', () async {
    log = FirestoreLog();
    firestoreLogger.info('before');
    logFirestoreSessionStart('match');
    firestoreLogger.info('a');
    logFirestoreSessionStart('restart');
    firestoreLogger.info('b');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.map((r) => r.message), ['before', '== match ==', 'a', '== restart ==', 'b']);

    logFirestoreSessionStart('match');
    firestoreLogger.info('c');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.map((r) => r.message), ['== restart ==', 'b', '== match ==', 'c']);
    expect(log.export(appVersion: '1', platform: 'iOS', now: DateTime(2026)), contains('entries: 4 (oldest dropped: 3)'));
  });

  test('場次開始印成一行 `時間 == 原因 ==`', () async {
    log = FirestoreLog();
    logFirestoreSessionStart('restart');
    expect(await body(), ['== restart ==']);
  });

  test('export：標頭在前，first 是最舊一筆的完整時間；紀錄由舊到新，每行以時分秒開頭', () async {
    log = FirestoreLog();
    firestoreLogger.info('first');
    firestoreLogger.severe('second');
    await Future<void>.delayed(Duration.zero);
    final now = DateTime(2026, 12, 6, 14, 5);
    final lines = log.export(appVersion: '0.0.1+1', platform: 'iOS', uid: null, now: now).split('\n');
    final first = log.entries[0];
    expect(lines.take(7), [
      '== Firestore log ==',
      'copied: ${formatLogTime(now)}',
      'app: 0.0.1+1   platform: iOS   uid: none',
      'entries: 2 (oldest dropped: 0)',
      'first: ${formatLogTime(first.time)}',
      '${formatLogClock(first.time)} first',
      '${formatLogClock(log.entries[1].time)} SEVERE second',
    ]);
  });

  test('沒有紀錄時不印 first', () {
    log = FirestoreLog();
    final text = log.export(appVersion: '1', platform: 'iOS', now: DateTime(2026));
    expect(text, isNot(contains('first:')));
  });

  test('房間第一筆是基準：攤平全部欄位，body 先解開；標頭帶 server updatedAt，不列進欄位', () async {
    log = FirestoreLog();
    final at = DateTime(2026, 12, 6, 14, 3, 21, 400);
    room({
      'state': 'playing',
      'title': '',
      'updatedAt': Timestamp.fromDate(at),
      'participants': [
        {'id': 'u1', 'name': 'A'},
      ],
      'body': jsonEncode({
        'round': 1,
        'deck': ['C1', 'S5'],
        'payload': {},
        'players': [
          {'uid': 'u1', 'cards': <String>[]},
        ],
      }),
    });
    expect(await body(), [
      '[room] rooms/r1 (server 14:03:21.400)',
      '  state: playing',
      '  title: ""',
      '  participants[0].id: u1',
      '  participants[0].name: A',
      '  body.round: 1',
      '  body.deck: [C1,S5]',
      '  body.payload: {}',
      '  body.players[0].uid: u1',
      '  body.players[0].cards: []',
    ]);
  });

  test('之後只印差異：舊 → 新；新增或刪掉的欄位寫（無）；updatedAt 不算差異', () async {
    log = FirestoreLog();
    room({'a': 1, 'b': 'x', 'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 1))});
    room({
      'a': 2,
      'c': true,
      'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 2)),
      'body': jsonEncode({
        'hand': ['C1', 'S5', 'H9'],
      }),
    });
    room({
      'a': 2,
      'c': true,
      'updatedAt': Timestamp.fromDate(DateTime(2026, 1, 1, 3)),
      'body': jsonEncode({
        'hand': ['C1', 'S5', 'H9'],
      }),
    });
    expect((await body()).skip(3), [
      '[room] rooms/r1 (server 02:00:00.000)',
      '  a: 1 → 2',
      '  b: x → （無）',
      '  c: （無） → true',
      '  body.hand: （無） → [C1,S5,H9]',
      '[room] rooms/r1 (server 03:00:00.000)',
      '  （無變化）',
    ]);
  });

  test('文件不存在印（不存在）', () async {
    log = FirestoreLog();
    room({'a': 1});
    room(null);
    expect((await body()).skip(2), ['[room] rooms/r1', '  （不存在）']);
  });

  test('每條監聽（標籤＋路徑）各自有基準', () async {
    log = FirestoreLog();
    room({'a': 1});
    room({'a': 1}, path: 'rooms/r2');
    expect(await body(), ['[room] rooms/r1', '  a: 1', '[room] rooms/r2', '  a: 1']);
  });

  test('超過上限丟掉舊的之後，留下的第一筆成為新的基準', () async {
    log = FirestoreLog(capacity: 2);
    room({'a': 1});
    room({'a': 2});
    room({'a': 3});
    expect(await body(), ['[room] rooms/r1', '  a: 2', '[room] rooms/r1', '  a: 2 → 3']);
  });

  test('查詢以文件 id 比對：新增印全部欄位，有改的印差異，刪除的最後印 - id', () async {
    log = FirestoreLog();
    requests({});
    requests({
      'q1': {
        'participantId': 'u2',
        'createdAt': Timestamp.fromDate(DateTime(2026, 1, 1, 9, 8, 7, 6)),
        'body': {'action': 'game_action', 'name': 'hit', 'payload': {}},
      },
      'q2': {'n': 1},
    });
    requests({
      'q2': {'n': 2},
    });
    expect(await body(), [
      '[requests] rooms/r1/requests',
      '  （無文件）',
      '[requests] rooms/r1/requests',
      '  + q1',
      '    participantId: u2',
      '    createdAt: 09:08:07.006',
      '    body.action: game_action',
      '    body.name: hit',
      '    body.payload: {}',
      '  + q2',
      '    n: 1',
      '[requests] rooms/r1/requests',
      '  ~ q2',
      '    n: 1 → 2',
      '  - q1',
    ]);
  });

  test('查詢基準印出每份文件；內容沒變印（無變化）', () async {
    log = FirestoreLog();
    requests({
      'q1': {'n': 1},
    });
    requests({
      'q1': {'n': 1},
    });
    expect(await body(), [
      '[requests] rooms/r1/requests',
      '  + q1',
      '    n: 1',
      '[requests] rooms/r1/requests',
      '  （無變化）',
    ]);
  });

  test('送出：印 body 的每個欄位，本地請求加 local', () async {
    log = FirestoreLog();
    logFirestoreSend('r1', {'action': 'game_action', 'name': 'stand', 'payload': {'n': 1}}, local: false);
    logFirestoreSend('r1', {'action': 'start_game'}, local: true);
    expect(await body(), [
      '[send] rooms/r1 action=game_action name=stand payload={"n":1}',
      '[send] rooms/r1 action=start_game local',
    ]);
  });

  test('錯誤紀錄為 SEVERE，一行', () async {
    log = FirestoreLog();
    logFirestoreError('requests', 'rooms/r1/requests', 'permission-denied');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.single.level, Level.SEVERE);
    expect(await body(), ['SEVERE [requests] rooms/r1/requests error: permission-denied']);
  });
}

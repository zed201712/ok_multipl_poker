import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:ok_multipl_poker/firestore_log/firestore_log.dart';

/// docs/specs/firestore-log.md
void main() {
  late FirestoreLog log;
  final firestoreLogger = Logger(FirestoreLog.loggerName);

  tearDown(() => log.dispose());

  test('時間格式含日期、毫秒與時區', () {
    log = FirestoreLog();
    final t = DateTime(2026, 12, 6, 4, 3, 1, 7);
    final offset = t.timeZoneOffset;
    final sign = offset.isNegative ? '-' : '+';
    final h = offset.inHours.abs().toString().padLeft(2, '0');
    final m = (offset.inMinutes.abs() % 60).toString().padLeft(2, '0');
    expect(formatLogTime(t), '2026-12-06 04:03:01.007$sign$h:$m');
  });

  test('只收 firestore logger 的紀錄', () async {
    log = FirestoreLog();
    firestoreLogger.info('a');
    Logger('other').info('b');
    await Future<void>.delayed(Duration.zero);
    expect(log.entries.map((r) => r.message), ['a']);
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

  test('export：標頭在前，紀錄由舊到新，每筆以時間與等級開頭', () async {
    log = FirestoreLog();
    firestoreLogger.info('first');
    firestoreLogger.severe('second');
    await Future<void>.delayed(Duration.zero);
    final now = DateTime(2026, 12, 6, 14, 5);
    final text = log.export(appVersion: '0.0.1+1', platform: 'iOS', uid: null, now: now);
    final lines = text.split('\n');
    expect(lines[0], '== Firestore log ==');
    expect(lines[1], 'copied: ${formatLogTime(now)}');
    expect(lines[2], 'app: 0.0.1+1   platform: iOS   uid: none');
    expect(lines[3], 'entries: 2 (oldest dropped: 0)');
    final first = log.entries[0];
    expect(text, contains('${formatLogTime(first.time)} INFO first\n'));
    expect(text.indexOf('INFO first'), lessThan(text.indexOf('SEVERE second')));
  });

  test('快照紀錄：標籤、路徑、metadata 與 JSON，Timestamp 寫成時間字串', () async {
    log = FirestoreLog();
    final at = DateTime(2026, 12, 6, 14, 3, 21, 457);
    logFirestoreSnapshot(
      'room',
      'rooms/r1',
      {'state': 'playing', 'updatedAt': Timestamp.fromDate(at)},
      fromCache: false,
      pendingWrites: true,
    );
    await Future<void>.delayed(Duration.zero);
    final record = log.entries.single;
    expect(record.level, Level.INFO);
    expect(
      record.message,
      '[room] rooms/r1 fromCache=false pendingWrites=true\n'
      '{"state":"playing","updatedAt":"${formatLogTime(at)}"}',
    );
  });

  test('錯誤紀錄為 SEVERE', () async {
    log = FirestoreLog();
    logFirestoreError('requests', 'rooms/r1/requests', 'permission-denied');
    await Future<void>.delayed(Duration.zero);
    final record = log.entries.single;
    expect(record.level, Level.SEVERE);
    expect(record.message, '[requests] rooms/r1/requests error: permission-denied');
  });
}

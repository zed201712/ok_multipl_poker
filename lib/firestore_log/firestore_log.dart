import 'dart:async';
import 'dart:collection';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:logging/logging.dart';

/// 連線紀錄：保留 `firestore` logger 最近的紀錄，供設定畫面複製（docs/specs/firestore-log.md）。
class FirestoreLog {
  static const loggerName = 'firestore';

  final int capacity;
  final _entries = ListQueue<LogRecord>();
  int _dropped = 0;
  late final StreamSubscription<LogRecord> _subscription;

  FirestoreLog({this.capacity = 500}) {
    _subscription = Logger.root.onRecord.where((r) => r.loggerName == loggerName).listen(_add);
  }

  /// 由舊到新。
  List<LogRecord> get entries => List.unmodifiable(_entries);

  void _add(LogRecord record) {
    _entries.addLast(record);
    if (_entries.length > capacity) {
      _entries.removeFirst();
      _dropped++;
    }
  }

  String export({required String appVersion, required String platform, String? uid, DateTime? now}) {
    final buffer = StringBuffer()
      ..writeln('== Firestore log ==')
      ..writeln('copied: ${formatLogTime(now ?? DateTime.now())}')
      ..writeln('app: $appVersion   platform: $platform   uid: ${uid ?? 'none'}')
      ..writeln('entries: ${_entries.length} (oldest dropped: $_dropped)');
    for (final r in _entries) {
      buffer.writeln('${formatLogTime(r.time)} ${r.level.name} ${r.message}');
    }
    return buffer.toString();
  }

  void dispose() => _subscription.cancel();
}

final _logger = Logger(FirestoreLog.loggerName);

/// 記錄收到的一次快照；[data] 是解析前的原始資料。
void logFirestoreSnapshot(
  String tag,
  String path,
  Object? data, {
  required bool fromCache,
  required bool pendingWrites,
}) {
  final json = jsonEncode(data, toEncodable: (v) => v is Timestamp ? formatLogTime(v.toDate()) : v.toString());
  _logger.info('[$tag] $path fromCache=$fromCache pendingWrites=$pendingWrites\n$json');
}

void logFirestoreDocument(String tag, DocumentSnapshot<Map<String, dynamic>> doc) => logFirestoreSnapshot(
      tag,
      doc.reference.path,
      doc.data(),
      fromCache: doc.metadata.isFromCache,
      pendingWrites: doc.metadata.hasPendingWrites,
    );

void logFirestoreQuery(String tag, String path, QuerySnapshot<Map<String, dynamic>> snapshot) => logFirestoreSnapshot(
      tag,
      path,
      {for (final doc in snapshot.docs) doc.id: doc.data()},
      fromCache: snapshot.metadata.isFromCache,
      pendingWrites: snapshot.metadata.hasPendingWrites,
    );

void logFirestoreError(String tag, String path, Object error) => _logger.severe('[$tag] $path error: $error');

/// `yyyy-MM-dd HH:mm:ss.SSS±hh:mm`，本機時間。
String formatLogTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final offset = t.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  return '${t.year}-${two(t.month)}-${two(t.day)} ${two(t.hour)}:${two(t.minute)}:${two(t.second)}'
      '.${t.millisecond.toString().padLeft(3, '0')}'
      '$sign${two(offset.inHours.abs())}:${two(offset.inMinutes.abs() % 60)}';
}

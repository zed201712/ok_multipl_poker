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

  /// 最多保留的場次數，見 docs/specs/firestore-log.md「保留」。
  static const maxSessions = 2;

  FirestoreLog({this.capacity = 1000}) {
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
    var sessions = _entries.where((r) => r.object is _SessionStart).length;
    if (record.object is _SessionStart && sessions > maxSessions) {
      // 丟到剩下 maxSessions 個標記，且最舊一筆就是標記
      while (sessions > maxSessions || _entries.first.object is! _SessionStart) {
        if (_entries.removeFirst().object is _SessionStart) sessions--;
        _dropped++;
      }
    }
  }

  String export({required String appVersion, required String platform, String? uid, DateTime? now}) {
    final buffer = StringBuffer()
      ..writeln('== Firestore log ==')
      ..writeln('copied: ${formatLogTime(now ?? DateTime.now())}')
      ..writeln('app: $appVersion   platform: $platform   uid: ${uid ?? 'none'}')
      ..writeln('entries: ${_entries.length} (oldest dropped: $_dropped)');
    if (_entries.isNotEmpty) buffer.writeln('first: ${formatLogTime(_entries.first.time)}');

    // 每條監聽上一次的內容；第一筆就是基準
    final previous = <String, Object?>{};
    for (final r in _entries) {
      final clock = formatLogClock(r.time);
      final snapshot = r.object;
      if (snapshot is! FirestoreSnapshotLog) {
        buffer.writeln(r.level == Level.INFO ? '$clock ${r.message}' : '$clock ${r.level.name} ${r.message}');
        continue;
      }
      final key = '${snapshot.tag} ${snapshot.path}';
      final isBaseline = !previous.containsKey(key);
      buffer.writeln('$clock ${snapshot.header}');
      final List<String> lines;
      if (snapshot.isQuery) {
        final docs = {
          for (final MapEntry(:key, :value) in (snapshot.data as Map<String, Map<String, dynamic>>).entries)
            key: flattenLogFields(value),
        };
        lines = isBaseline && docs.isEmpty
            ? ['（無文件）']
            : _diffDocs(isBaseline ? const {} : previous[key] as Map<String, Map<String, String>>, docs);
        previous[key] = docs;
      } else {
        final data = snapshot.data as Map<String, dynamic>?;
        final fields = data == null ? null : flattenLogFields(data);
        final before = previous[key] as Map<String, String>?;
        lines = fields == null
            ? (isBaseline || before != null ? ['（不存在）'] : [])
            : _diffFields(isBaseline ? const {} : before ?? const {}, fields, baseline: isBaseline);
        previous[key] = fields;
      }
      for (final line in lines.isEmpty ? ['（無變化）'] : lines) {
        buffer.writeln('  $line');
      }
    }
    return buffer.toString();
  }

  void dispose() => _subscription.cancel();
}

/// 基準印 `路徑: 值`；之後只印有變的 `路徑: 舊 → 新`。
List<String> _diffFields(Map<String, String> before, Map<String, String> now, {bool baseline = false}) {
  if (baseline) return [for (final MapEntry(:key, :value) in now.entries) '$key: $value'];
  return [
    for (final key in {...before.keys, ...now.keys})
      if (before[key] != now[key]) '$key: ${before[key] ?? '（無）'} → ${now[key] ?? '（無）'}',
  ];
}

/// 以文件 id 比對：新增 `+ id` 與全部欄位，刪除 `- id`，有改 `~ id` 與差異。
List<String> _diffDocs(Map<String, Map<String, String>> before, Map<String, Map<String, String>> now) => [
      for (final MapEntry(:key, :value) in now.entries)
        if (before[key] case final old?)
          if (_diffFields(old, value) case final diff when diff.isNotEmpty) ...['~ $key', for (final d in diff) '  $d']
          else ...[]
        else ...['+ $key', for (final f in _diffFields(const {}, value, baseline: true)) '  $f'],
      for (final key in before.keys)
        if (!now.containsKey(key)) '- $key',
    ];

/// 文件欄位攤平成 `路徑: 值`，見 docs/specs/firestore-log.md「複製的內容」。
Map<String, String> flattenLogFields(Map<String, dynamic> data) {
  final out = <String, String>{};
  void flatten(String path, Object? value) {
    if (value is Map) {
      if (value.isEmpty) out[path] = '{}';
      for (final MapEntry(:key, :value) in value.entries) {
        flatten(path.isEmpty ? '$key' : '$path.$key', value);
      }
    } else if (value is List && value.any((v) => v is Map || v is List)) {
      for (final (i, v) in value.indexed) {
        flatten('$path[$i]', v);
      }
    } else if (value is List) {
      out[path] = '[${value.map(_value).join(',')}]';
    } else {
      out[path] = _value(value);
    }
  }

  for (final MapEntry(:key, :value) in data.entries) {
    if (key == 'updatedAt') continue;
    flatten(key, key == 'body' && value is String ? _tryDecode(value) : value);
  }
  return out;
}

Object? _tryDecode(String json) {
  try {
    return jsonDecode(json);
  } on FormatException {
    return json;
  }
}

String _value(Object? v) => switch (v) {
      Timestamp() => formatLogClock(v.toDate()),
      '' => '""',
      _ => '$v',
    };

/// 一次快照的原始資料，存在 `LogRecord.object`，匯出時才轉成文字。
class FirestoreSnapshotLog {
  final String tag;
  final String path;
  final bool isQuery;

  /// 文件：欄位（不存在時 null）；查詢：`{文件 id: 欄位}`。
  final Object? data;

  FirestoreSnapshotLog.document(this.tag, this.path, Map<String, dynamic>? this.data) : isQuery = false;

  FirestoreSnapshotLog.query(this.tag, this.path, Map<String, Map<String, dynamic>> this.data) : isQuery = true;

  String get header {
    final updatedAt = isQuery ? null : (data as Map<String, dynamic>?)?['updatedAt'];
    return updatedAt is Timestamp ? '[$tag] $path (server ${formatLogClock(updatedAt.toDate())})' : '[$tag] $path';
  }

  @override
  String toString() => '[$tag] $path';
}

final _logger = Logger(FirestoreLog.loggerName);

void logFirestoreDocument(String tag, DocumentSnapshot<Map<String, dynamic>> doc) =>
    _logger.info(FirestoreSnapshotLog.document(tag, doc.reference.path, doc.data()));

void logFirestoreQuery(String tag, String path, QuerySnapshot<Map<String, dynamic>> snapshot) =>
    _logger.info(FirestoreSnapshotLog.query(tag, path, {for (final doc in snapshot.docs) doc.id: doc.data()}));

void logFirestoreError(String tag, String path, Object error) => _logger.severe('[$tag] $path error: $error');

/// 記錄自己送出的請求；[body] 每個欄位印成 `key=值`。
void logFirestoreSend(String roomId, Map<String, dynamic> body, {required bool local}) {
  final fields = [for (final MapEntry(:key, :value) in body.entries) '$key=${value is String ? value : jsonEncode(value)}'];
  _logger.info(['[send] rooms/$roomId', ...fields, if (local) 'local'].join(' '));
}

/// 記錄場次開始（[reason]：`match`、`restart`），只保留最近 [FirestoreLog.maxSessions] 場。
void logFirestoreSessionStart(String reason) => _logger.info(_SessionStart(reason));

class _SessionStart {
  final String reason;

  const _SessionStart(this.reason);

  @override
  String toString() => '== $reason ==';
}

/// `yyyy-MM-dd HH:mm:ss.SSS±hh:mm`，本機時間。
String formatLogTime(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  final offset = t.timeZoneOffset;
  final sign = offset.isNegative ? '-' : '+';
  return '${t.year}-${two(t.month)}-${two(t.day)} ${formatLogClock(t)}'
      '$sign${two(offset.inHours.abs())}:${two(offset.inMinutes.abs() % 60)}';
}

/// `HH:mm:ss.SSS`，本機時間。
String formatLogClock(DateTime t) {
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}.${t.millisecond.toString().padLeft(3, '0')}';
}

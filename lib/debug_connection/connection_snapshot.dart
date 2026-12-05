import 'package:cloud_firestore/cloud_firestore.dart';

import '../entities/room.dart';
import '../entities/room_state.dart';

/// 除錯視窗某一次看到的完整狀態：區塊名稱 → 欄位路徑 → 顯示的值。
/// 見 docs/specs/debug-connection.md「視窗內容」。
class ConnectionSnapshot {
  final Map<String, Map<String, String>> sections;

  const ConnectionSnapshot(this.sections);
}

/// 一個欄位這次的變動。[oldValue] 為 null 表示這次新增；[removed] 表示這次消失。
class FieldChange {
  final String? oldValue;
  final bool removed;

  const FieldChange({this.oldValue, this.removed = false});
}

/// 把巢狀的 JSON 攤平成「路徑 → 值」：物件用 `.`、清單用 `[索引]`；空的清單與物件保留成一個欄位。
Map<String, String> flattenJson(Map<String, dynamic> json) {
  final result = <String, String>{};
  void visit(String path, Object? value) {
    if (value is Map && value.isNotEmpty) {
      value.forEach((key, child) => visit(path.isEmpty ? '$key' : '$path.$key', child));
    } else if (value is List && value.isNotEmpty) {
      for (var i = 0; i < value.length; i++) {
        visit('$path[$i]', value[i]);
      }
    } else {
      result[path] = _display(value);
    }
  }

  json.forEach(visit);
  return result;
}

String _display(Object? value) {
  if (value is Map) return '{}';
  if (value is List) return '[]';
  if (value is Timestamp) {
    final t = value.toDate().toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(t.hour)}:${two(t.minute)}:${two(t.second)}';
  }
  return '$value';
}

Map<String, dynamic> _withoutBody(Room room) => room.toJson()..remove('body');

ConnectionSnapshot buildConnectionSnapshot({
  required String? uid,
  required String collection,
  RoomState? roomState,
  List<Room> rooms = const [],
  Map<String, dynamic>? gameState,
}) {
  final room = roomState?.room;
  return ConnectionSnapshot({
    '連線': {
      'uid': '$uid',
      '集合': collection,
      '房間': room?.roomId ?? '無',
      '房主': room == null ? '—' : (room.managerUid == uid ? '是' : '否'),
    },
    '房間文件': room == null ? {} : flattenJson(_withoutBody(room)),
    '遊戲狀態': gameState == null ? {} : flattenJson(gameState),
    'requests': flattenJson({for (final r in roomState?.requests ?? const []) r.requestId: r.toJson()}),
    'responses': flattenJson({for (final r in roomState?.responses ?? const []) r.responseId: r.toJson()}),
    '公開房間清單': flattenJson({for (final r in rooms) r.roomId: _withoutBody(r)}),
  });
}

/// 和上一次比對，回傳每個區塊裡這次新增、改變或消失的欄位；沒有上一次時沒有變動。
Map<String, Map<String, FieldChange>> diffSnapshots(ConnectionSnapshot? previous, ConnectionSnapshot current) {
  if (previous == null) return {};
  final result = <String, Map<String, FieldChange>>{};
  final sectionNames = {...previous.sections.keys, ...current.sections.keys};
  for (final name in sectionNames) {
    final before = previous.sections[name] ?? const {};
    final after = current.sections[name] ?? const {};
    final changes = <String, FieldChange>{
      for (final e in after.entries)
        if (before[e.key] != e.value) e.key: FieldChange(oldValue: before[e.key]),
      for (final e in before.entries)
        if (!after.containsKey(e.key)) e.key: FieldChange(oldValue: e.value, removed: true),
    };
    if (changes.isNotEmpty) result[name] = changes;
  }
  return result;
}

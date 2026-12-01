import 'dart:math';

import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';

/// 用固定的種子 0..count-1 各跑一次 [body]。
///
/// [body] 把每一步動作寫進 log；失敗時訊息附上種子與完整步驟，
/// 用同一個種子就能重現同一局（見 AI測試原則.md §2 鐵則測試）。
void forAllSeeds(int count, void Function(Random random, List<String> log) body) {
  for (var seed = 0; seed < count; seed++) {
    final log = <String>[];
    try {
      body(Random(seed), log);
    } catch (e) {
      throw StateError('seed=$seed 失敗：$e\n步驟：\n${log.join('\n')}');
    }
  }
}

/// 建立 [playerCount] 位玩家（p1, p2, ...）的房間，座位由 delegate 隨機排。
Room makeRoom(int playerCount) {
  final ids = List.generate(playerCount, (i) => 'p${i + 1}');
  return Room(
    creatorUid: ids.first,
    managerUid: ids.first,
    title: 'property test',
    maxPlayers: playerCount,
    state: 'open',
    body: '',
    matchMode: '',
    visibility: 'public',
    randomizeSeats: true,
    participants: ids.map((id) => ParticipantInfo(id: id, name: id)).toList(),
  );
}

import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/sevens_ai/sevens_ai.dart';

import 'property_helpers.dart';

/// 接龍的鐵則：電腦玩家打完整局，每一步都要成立（規則見 docs/specs/sevens-rules.md）。
/// 對應分鏡 explain/images/接龍/接龍-測試.png 的 T7。
void main() {
  const games = 1000;

  String snapshot(SevensState s) => jsonEncode(s.toJson());

  void checkInvariants(SevensState s) {
    // 牌數守恆：手牌 + 桌上 + 蓋牌 = 52，沒有重複
    final all = [
      for (final p in s.participants) ...p.cards,
      for (final p in s.participants) ...p.coveredCards,
      ...s.tableCards,
    ];
    expect(all.length, 52, reason: '牌數守恆');
    expect(all.toSet().length, 52, reason: '沒有重複的牌');
    // JSON 來回轉換不變
    expect(snapshot(SevensState.fromJson(jsonDecode(snapshot(s)))), snapshot(s), reason: 'JSON 來回轉換');
  }

  test('1–4 人的房間（補滿 4 座位）由電腦玩家打完：每局 52 步內結束、守恆、沒有違規動作', () {
    forAllSeeds(games, (random, log) {
      final delegate = SevensDelegate(random: random);
      final room = makeRoom(1 + random.nextInt(4));
      final ai = SevensAI(aiUserId: '', delegate: delegate, onAction: (_) {});
      var state = delegate.initializeGame(room);
      log.add('開局 seats=${state.seats} starter=${state.starterId}');
      expect(state.seats.length, 4, reason: '不到 4 人補電腦玩家');
      checkInvariants(state);

      for (var step = 0; step < 52; step++) {
        expect(state.winner, isNull, reason: '第 $step 步前不該結束');
        final pid = state.currentPlayerId;
        final me = state.participants.firstWhere((p) => p.uid == pid);
        expect(me.cards, isNotEmpty, reason: '輪到的人一定還有牌');

        final play = ai.choosePlay(state, me.cards);
        final (action, card) = play != null ? ('play_card', play) : ('cover_card', ai.chooseCover(state, me));
        log.add('$pid $action $card');

        final next = delegate.processAction(room, state, action, pid, {'card': card});
        expect(snapshot(next), isNot(snapshot(state)), reason: '電腦玩家的動作一定合法、一定改變狀態');
        checkInvariants(next);
        state = next;
      }

      expect(state.winner, isNotNull, reason: '52 步後結束');
      expect(state.participants.every((p) => p.cards.isEmpty), isTrue);
      expect(state.winner, delegate.ranking(state).first);
    });
  });
}

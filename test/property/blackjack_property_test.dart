import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';

import 'property_helpers.dart';

/// 21 點的鐵則：1–6 人每一步隨機決定要牌／停牌打完 5 回合，每一步都要成立（規則見 docs/specs/blackjack-rules.md）。
void main() {
  const games = 1000;

  String snapshot(BlackjackState s) => jsonEncode(s.toJson());

  void checkInvariants(BlackjackState s) {
    // 牌數守恆：這回合的手牌 + 牌堆 = 52，沒有重複
    final all = [for (final p in s.participants) ...p.cards, ...s.deck];
    expect(all.length, 52, reason: '牌數守恆');
    expect(all.toSet().length, 52, reason: '沒有重複的牌');
    expect(s.round, inInclusiveRange(1, 5));
    expect(snapshot(BlackjackState.fromJson(jsonDecode(snapshot(s)))), snapshot(s), reason: 'JSON 來回轉換');
  }

  test('1–6 人隨機決定：守恆、每回合總分最多加給同點最高的人、5 回合後結束、winner 是總分最高的人', () {
    forAllSeeds(games, (random, log) {
      final delegate = BlackjackDelegate(random: random);
      final room = makeRoom(1 + random.nextInt(6));
      var state = delegate.initializeGame(room);
      log.add('開局 seats=${state.seats}');
      checkInvariants(state);

      // 每次迴圈是一個人的一次決定：每回合每人最多約 11 次，6 人 × 5 回合不到 400 次
      for (var step = 0; state.winner == null; step++) {
        expect(step, lessThan(400), reason: '一定會結束');
        final deciding = state.participants.where((p) => !p.stood && p.decision == '').toList();
        expect(deciding, isNotEmpty, reason: '還沒結束時一定有人要決定');
        final p = deciding[random.nextInt(deciding.length)];
        final action = random.nextBool() ? 'hit' : 'stand';
        log.add('round=${state.round} ${p.uid} $action');

        final before = state;
        final next = delegate.processAction(room, state, action, p.uid, {});
        expect(snapshot(next), isNot(snapshot(state)), reason: '還沒決定的人的決定一定改變狀態');
        checkInvariants(next);

        // 剛好結束一回合時檢查得分；新回合起手所有人都 21 會立刻再結束一回合，一次跳兩回合時不逐回合比對
        final oneRoundEnded = next.winner == null ? next.round == before.round + 1 : before.round == 5;
        if (oneRoundEnded) {
          // 回合結束：得分的人 = 上回合沒爆牌的最高點
          final hands = {for (final r in next.lastRound) r.uid: r.cards};
          final alive = hands.values.map(BlackjackDelegate.pointsOf).where((pt) => pt <= 21);
          final best = alive.isEmpty ? null : alive.reduce((a, b) => a > b ? a : b);
          for (final r in next.lastRound) {
            final gained = next.participants.firstWhere((x) => x.uid == r.uid).score -
                before.participants.firstWhere((x) => x.uid == r.uid).score;
            final shouldScore = best != null && BlackjackDelegate.pointsOf(r.cards) == best;
            expect(r.scored, shouldScore, reason: '${r.uid} 得分標記');
            expect(gained, shouldScore ? 1 : 0, reason: '${r.uid} 總分變化');
          }
        }
        state = next;
      }

      expect(state.round, 5, reason: '打滿 5 回合');
      final top = state.participants.map((p) => p.score).reduce((a, b) => a > b ? a : b);
      expect(state.winner, [for (final uid in state.seats) if (state.participants.firstWhere((p) => p.uid == uid).score == top) uid].join(','));
    });
  });
}

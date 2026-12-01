import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/big_two_state.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/game_internals/big_two_delegate.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';

import 'property_helpers.dart';

/// 大老二的鐵則：隨機打完整局，每一步都要成立（規則見 docs/specs/big-two-rules.md）。
void main() {
  // 每局每步都要列舉 18 張手牌的所有組合，局數取在整體約 10 秒內
  const games = 40;
  const comparisonRounds = 50;

  String snapshot(BigTwoState s) => jsonEncode(s.toJson());

  List<String> hand(BigTwoState s, String uid) =>
      s.participants.firstWhere((p) => p.uid == uid).cards;

  /// 每一步都要成立的鐵則。
  void checkInvariants(BigTwoState s) {
    // 1. 牌數守恆：52 張都在，沒有重複
    final all = [
      for (final p in s.participants) ...p.cards,
      ...s.lastPlayedHand,
      ...s.deckCards,
      ...s.discardCards,
    ];
    expect(all.length, 52, reason: '牌數守恆');
    expect(all.toSet().length, 52, reason: '沒有重複的牌');

    // 5. JSON 來回轉換不變
    expect(snapshot(BigTwoState.fromJson(jsonDecode(snapshot(s)))), snapshot(s), reason: 'JSON 來回轉換');
  }

  /// 隨機打一局，回傳房間與結束時的狀態。
  (Room, BigTwoState) playRandomGame(Random random, List<String> log) {
    final delegate = BigTwoDelegate(random: random);
    final room = makeRoom(2 + random.nextInt(3)); // 2–4 人
    var state = delegate.initializeGame(room);
    log.add('開局 seats=${state.seats}');
    checkInvariants(state);

    for (var step = 0; step < 1000 && state.winner == null; step++) {
      final pid = state.currentPlayerId;

      // 3. 不是自己的回合送出動作，狀態不變
      final other = state.seats.firstWhere((uid) => uid != pid);
      final otherHand = hand(state, other);
      if (otherHand.isNotEmpty) {
        final ignored = delegate.processAction(room, state, 'play_cards', other, {'cards': [otherHand.first]});
        expect(snapshot(ignored), snapshot(state), reason: '非目前玩家的動作不改狀態');
      }

      final combos = delegate.getAllPlayableCombinations(state, hand(state, pid).toPlayingCards());
      // 只在跟牌時 pass；第一手與自由出牌一定要出牌，送 pass 不改狀態
      final following = state.lockedHandType.isNotEmpty;
      if (!following) {
        final rejected = delegate.processAction(room, state, 'pass_turn', pid, {});
        expect(snapshot(rejected), snapshot(state), reason: '第一手或自由出牌不能 pass');
      }
      final pass = following && (combos.isEmpty || random.nextInt(3) == 0);

      final before = state;
      if (pass) {
        log.add('$pid pass');
        state = delegate.processAction(room, state, 'pass_turn', pid, {});
        expect(snapshot(state), isNot(snapshot(before)), reason: '跟牌時 pass 應被接受');
      } else {
        expect(combos, isNotEmpty, reason: '第一手或自由出牌時一定有牌可出');
        final cards = combos[random.nextInt(combos.length)].toStringCards();
        log.add('$pid 出 $cards（鎖定 ${state.lockedHandType}）');
        state = delegate.processAction(room, state, 'play_cards', pid, {'cards': cards});
        // 2. 查詢說可以出的牌，規則一定接受
        expect(state.lastPlayedHand, cards, reason: 'getAllPlayableCombinations 給的牌應被接受');
        expect(hand(state, pid).toSet().intersection(cards.toSet()), isEmpty, reason: '出的牌離開手牌');
      }
      checkInvariants(state);
    }
    return (room, state);
  }

  test('隨機打完整局：牌數守恆、查詢與規則一致、非目前玩家動作無效、JSON 不變、一定結束', () {
    forAllSeeds(games, (random, log) {
      final (room, end) = playRandomGame(random, log);

      // 4. 一定會結束；8. 贏家手牌為空
      expect(end.winner, isNotNull, reason: '1000 步內要有贏家');
      expect(hand(end, end.winner!), isEmpty, reason: '贏家手牌為空');

      // 8. 有贏家後出牌一律被忽略
      final loser = end.participants.firstWhere((p) => p.cards.isNotEmpty);
      final after = BigTwoDelegate().processAction(room, end, 'play_cards', loser.uid, {'cards': [loser.cards.first]});
      expect(snapshot(after), snapshot(end), reason: '有贏家後出牌被忽略');
    });
  });

  test('壓牌比較一致：不會互壓，且有遞移性', () {
    final delegate = BigTwoDelegate();
    forAllSeeds(comparisonRounds, (random, log) {
      // 從 4 手隨機手牌收集各種合法牌型
      final deck = PlayingCard.createDeck(random);
      final pool = <List<PlayingCard>>[];
      for (var i = 0; i < 4; i++) {
        final h = deck.sublist(i * 13, (i + 1) * 13);
        pool
          ..addAll(delegate.findSingles(h))
          ..addAll(delegate.findPairs(h))
          ..addAll(delegate.findStraights(h))
          ..addAll(delegate.findFullHouses(h))
          ..addAll(delegate.findFourOfAKinds(h))
          ..addAll(delegate.findStraightFlushes(h));
      }

      List<PlayingCard> pick() => pool[random.nextInt(pool.length)];
      for (var i = 0; i < 50; i++) {
        final a = pick(), b = pick(), c = pick();
        log.add('a=${a.toStringCards()} b=${b.toStringCards()} c=${c.toStringCards()}');

        // 7. 反對稱：A 壓 B，B 就不能壓 A
        expect(delegate.isBeating(a, b) && delegate.isBeating(b, a), isFalse, reason: '不會互壓');
        // 7. 遞移：A 壓 B、B 壓 C，則 A 壓 C
        if (delegate.isBeating(a, b) && delegate.isBeating(b, c)) {
          expect(delegate.isBeating(a, c), isTrue, reason: '遞移性');
        }
      }
    });
  });
}

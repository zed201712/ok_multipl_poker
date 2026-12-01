import 'dart:convert';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/poker_99_play_payload.dart';
import 'package:ok_multipl_poker/entities/poker_99_state.dart';
import 'package:ok_multipl_poker/game_internals/card_suit.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_action.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_delegate.dart';

import 'property_helpers.dart';

/// Poker 99 的鐵則：隨機打完整局，每一步都要成立（規則見 docs/specs/poker-99-rules.md）。
void main() {
  const games = 200;

  String snapshot(Poker99State s) => jsonEncode(s.toJson());

  List<String> hand(Poker99State s, String uid) =>
      s.participants.firstWhere((p) => p.uid == uid).cards;

  /// 每一步都要成立的鐵則。
  void checkInvariants(Poker99State s) {
    // 1. 牌數守恆：54 張都在，沒有重複（lastPlayedHand 也在棄牌堆最前面，不重複計算）
    final all = [
      for (final p in s.participants) ...p.cards,
      ...s.deckCards,
      ...s.discardCards,
    ];
    expect(all.length, 54, reason: '牌數守恆');
    expect(all.toSet().length, 54, reason: '沒有重複的牌');

    // 6. 分數範圍；存回的 targetPlayerId 一律是 ''
    expect(s.currentScore, inInclusiveRange(0, 99), reason: '分數 0–99');
    expect(s.targetPlayerId, '', reason: 'targetPlayerId 不存回');

    // 5. JSON 來回轉換不變
    expect(snapshot(Poker99State.fromJson(jsonDecode(snapshot(s)))), snapshot(s), reason: 'JSON 來回轉換');
  }

  /// 依功能牌表（spec「功能牌與點數」）隨機產生一個合法動作；只送合法的 value。
  Poker99PlayPayload randomMove(Random random, Poker99State s, PlayingCard card, String pid) {
    final code = PlayingCard.cardToString(card);
    final score = s.currentScore;
    T pickOne<T>(List<T> xs) => xs[random.nextInt(xs.length)];
    String randomTarget() => pickOne(s.seats.where((uid) => uid != pid).toList());

    Poker99PlayPayload addOrSub(int n) => score + n <= 99 && random.nextBool()
        ? Poker99PlayPayload(cards: [code], action: Poker99Action.increase, value: n)
        : Poker99PlayPayload(cards: [code], action: Poker99Action.decrease, value: -n);

    if (card.isJoker()) {
      final action = pickOne([
        Poker99Action.skip,
        Poker99Action.reverse,
        Poker99Action.target,
        Poker99Action.setToZero,
        Poker99Action.setTo99,
      ]);
      return Poker99PlayPayload(
        cards: [code],
        action: action,
        targetPlayerId: action == Poker99Action.target ? randomTarget() : '',
      );
    }
    if (card.suit == CardSuit.spades && card.value == 1) {
      return score + 1 <= 99 && random.nextBool()
          ? Poker99PlayPayload(cards: [code], action: Poker99Action.increase, value: 1)
          : Poker99PlayPayload(cards: [code], action: Poker99Action.setToZero);
    }
    switch (card.value) {
      case 4:
        return Poker99PlayPayload(cards: [code], action: Poker99Action.reverse);
      case 5:
        return Poker99PlayPayload(cards: [code], action: Poker99Action.target, targetPlayerId: randomTarget());
      case 10:
        return addOrSub(10);
      case 11:
        return Poker99PlayPayload(cards: [code], action: Poker99Action.skip);
      case 12:
        return addOrSub(20);
      case 13:
        return Poker99PlayPayload(cards: [code], action: Poker99Action.setTo99);
      default: // A（非黑桃）、2、3、6–9
        return Poker99PlayPayload(cards: [code], action: Poker99Action.increase, value: card.value);
    }
  }

  test('隨機打完整局：牌數守恆、分數範圍、查詢與規則一致、非目前玩家動作無效、JSON 不變、一定結束', () {
    forAllSeeds(games, (random, log) {
      final delegate = Poker99Delegate(random: random);
      final room = makeRoom(2 + random.nextInt(5)); // 2–6 人
      var state = delegate.initializeGame(room);
      log.add('開局 seats=${state.seats}');
      checkInvariants(state);

      // 4. 一定會結束：每次出牌都有一張牌進棄牌堆，最多 54 次
      for (var step = 0; step < 54 && state.winner == null; step++) {
        final pid = state.currentPlayerId;

        // 3. 不是自己的回合送出動作，狀態不變
        final other = state.seats.firstWhere((uid) => uid != pid);
        final otherHand = hand(state, other);
        if (otherHand.isNotEmpty) {
          final payload = Poker99PlayPayload(cards: [otherHand.first], action: Poker99Action.skip);
          final ignored = delegate.processAction(room, state, 'play_cards', other, payload.toJson());
          expect(snapshot(ignored), snapshot(state), reason: '非目前玩家的動作不改狀態');
        }

        // 遊戲進行中，輪到的玩家一定有牌可出（否則勝負判定應已結束對局）
        final playable = delegate.getPlayableCards(state, hand(state, pid).toPlayingCards());
        expect(playable, isNotEmpty, reason: '輪到的玩家一定有牌可出');

        // 3. 會超過 99 的出牌不改狀態
        final overflow = hand(state, pid).toPlayingCards().where((c) => !playable.contains(c));
        for (final c in overflow) {
          final payload = Poker99PlayPayload(
              cards: [PlayingCard.cardToString(c)], action: Poker99Action.increase, value: c.value);
          final rejected = delegate.processAction(room, state, 'play_cards', pid, payload.toJson());
          expect(snapshot(rejected), snapshot(state), reason: '超過 99 的出牌不改狀態');
        }

        final card = playable[random.nextInt(playable.length)];
        final payload = randomMove(random, state, card, pid);
        log.add('$pid 出 ${payload.cards.first} ${payload.action.toJson()} value=${payload.value} '
            'target=${payload.targetPlayerId}（分數 ${state.currentScore}）');

        final discardBefore = state.discardCards.length;
        state = delegate.processAction(room, state, 'play_cards', pid, payload.toJson());
        // 2. 查詢說可以出的牌＋合法動作，規則一定接受
        expect(state.discardCards.length, discardBefore + 1, reason: 'getPlayableCards 給的牌應被接受');
        expect(state.lastPlayedHand, payload.cards, reason: '出的牌成為 lastPlayedHand');
        checkInvariants(state);
      }

      expect(state.winner, isNotNull, reason: '54 次出牌內要有贏家');

      // 8. 有贏家後出牌一律被忽略
      final holder = state.participants.where((p) => p.cards.isNotEmpty).firstOrNull;
      if (holder != null) {
        final payload = Poker99PlayPayload(cards: [holder.cards.first], action: Poker99Action.skip);
        final after = delegate.processAction(room, state, 'play_cards', holder.uid, payload.toJson());
        expect(snapshot(after), snapshot(state), reason: '有贏家後出牌被忽略');
      }
    });
  });
}

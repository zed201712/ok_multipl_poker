import 'dart:math';

import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/poker_99_play_payload.dart';
import 'package:ok_multipl_poker/entities/poker_99_state.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/game_internals/card_suit.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/game_internals/poker_99_action.dart';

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

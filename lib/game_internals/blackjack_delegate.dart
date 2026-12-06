import 'dart:math';

import 'package:collection/collection.dart';
import 'package:flutter/foundation.dart';
import 'package:ok_multipl_poker/entities/blackjack_player.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_delegate.dart';

/// 21 點規則，見 docs/specs/blackjack-rules.md。
class BlackjackDelegate extends TurnBasedGameDelegate<BlackjackState> {
  static const rounds = 5;

  /// 洗牌與排座位用；傳入固定種子可以重現同一局。
  final Random? _random;

  BlackjackDelegate({Random? random}) : _random = random;

  static bool isBotId(String uid) => uid.startsWith('bot_');

  static int _rank(String card) => int.parse(card.substring(1));

  static int _hardPoints(List<String> cards) => cards.map((c) => min(_rank(c), 10)).sum;

  /// 有 A 且加 10 不超過 21 時，其中一張 A 算 11。
  static bool isSoft(List<String> cards) => cards.any((c) => _rank(c) == 1) && _hardPoints(cards) + 10 <= 21;

  static int pointsOf(List<String> cards) => _hardPoints(cards) + (isSoft(cards) ? 10 : 0);

  static bool isBust(List<String> cards) => pointsOf(cards) > 21;

  @override
  BlackjackState initializeGame(Room room) {
    return deal(room, PlayingCard.createDeck(_random).toStringCards());
  }

  /// 用 [deck] 開第 1 回合；測試用來固定起手牌。
  @visibleForTesting
  BlackjackState deal(Room room, List<String> deck) {
    final seats = List<String>.from(room.seats);
    if (room.randomizeSeats) seats.shuffle(_random);
    if (seats.length == 1) seats.add('bot_1');

    final players = [
      for (final uid in seats)
        () {
          final info = room.participants.firstWhereOrNull((p) => p.id == uid);
          final botNumber = isBotId(uid) ? int.parse(uid.substring(4)) : 0;
          return BlackjackPlayer(
            uid: uid,
            name: info?.name ?? 'Bot $botNumber',
            avatarNumber: info?.avatarNumber ?? botNumber,
            isBot: isBotId(uid),
            cards: const [],
          );
        }(),
    ];
    return _startRound(BlackjackState(participants: players, seats: seats, deck: const [], round: 1), deck);
  }

  /// 每人兩張、清空本回合狀態；起手 21 直接停；所有人都停了就直接結束回合。
  BlackjackState _startRound(BlackjackState state, List<String> deck) {
    final n = state.participants.length;
    final players = [
      for (var i = 0; i < n; i++)
        () {
          final cards = [deck[i], deck[i + n]];
          return state.participants[i].copyWith(cards: cards, stood: pointsOf(cards) == 21, decision: '');
        }(),
    ];
    final next = state.copyWith(participants: players, deck: deck.sublist(2 * n));
    return players.every((p) => p.stood) ? _endRound(next) : next;
  }

  @override
  BlackjackState processAction(
      Room room, BlackjackState currentState, String actionName, String participantId, Map<String, dynamic> payload) {
    if (actionName == 'request_restart') {
      return currentState.winner == null ? currentState : _requestRestart(room, currentState, participantId);
    }
    if (actionName != 'hit' && actionName != 'stand') return currentState;
    if (currentState.winner != null) return currentState;
    final index = currentState.participants.indexWhere((p) => p.uid == participantId);
    if (index == -1) return currentState;
    final player = currentState.participants[index];
    if (player.stood || player.decision.isNotEmpty) return currentState;

    final participants = List<BlackjackPlayer>.from(currentState.participants);
    participants[index] = player.copyWith(decision: actionName);
    final decided = currentState.copyWith(participants: participants);
    final waiting = participants.any((p) => !p.stood && p.decision.isEmpty);
    return waiting ? decided : _resolveStep(decided);
  }

  /// 所有人都決定了：停牌的停；要牌的照座位順序各抽一張，爆牌或 21 就停。
  BlackjackState _resolveStep(BlackjackState state) {
    final deck = List<String>.from(state.deck);
    final players = [
      for (final p in state.participants)
        switch (p.decision) {
          'stand' => p.copyWith(stood: true, decision: ''),
          'hit' => () {
              final cards = [...p.cards, deck.removeAt(0)];
              return p.copyWith(cards: cards, stood: pointsOf(cards) >= 21, decision: '');
            }(),
          _ => p,
        },
    ];
    final next = state.copyWith(participants: players, deck: deck);
    return players.every((p) => p.stood) ? _endRound(next) : next;
  }

  /// 沒爆牌的最高點 +1；第 5 回合後結束，否則重新發牌。
  BlackjackState _endRound(BlackjackState state) {
    final alive = state.participants.where((p) => !isBust(p.cards)).map((p) => pointsOf(p.cards));
    final best = alive.maxOrNull;
    bool scored(BlackjackPlayer p) => best != null && !isBust(p.cards) && pointsOf(p.cards) == best;

    final players = [for (final p in state.participants) p.copyWith(score: p.score + (scored(p) ? 1 : 0))];
    final lastRound = [for (final p in state.participants) RoundEntry(uid: p.uid, cards: p.cards, scored: scored(p))];
    final ended = state.copyWith(participants: players, lastRound: lastRound);

    if (state.round >= rounds) {
      final winners = [for (final uid in ended.seats) if (rankOf(ended, uid) == 1) uid];
      return ended.copyWith(winner: winners.join(','));
    }
    return _startRound(ended.copyWith(round: state.round + 1), PlayingCard.createDeck(_random).toStringCards());
  }

  BlackjackState _requestRestart(Room room, BlackjackState state, String participantId) {
    final requesters = {...state.restartRequesters, participantId}.toList();
    final humans = state.participants.where((p) => !p.isBot).map((p) => p.uid);
    if (humans.every(requesters.contains)) return initializeGame(room);
    return state.copyWith(restartRequesters: requesters);
  }

  /// 總分比自己高的人數 + 1。
  int rankOf(BlackjackState state, String uid) {
    final mine = state.player(uid).score;
    return state.participants.where((p) => p.score > mine).length + 1;
  }

  @override
  String? getCurrentPlayer(BlackjackState state) => state.currentPlayerId;

  @override
  String? getWinner(BlackjackState state) => state.winner;

  @override
  BlackjackState stateFromJson(Map<String, dynamic> json) => BlackjackState.fromJson(json);

  @override
  Map<String, dynamic> stateToJson(BlackjackState state) => state.toJson();
}

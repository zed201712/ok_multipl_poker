import 'dart:math';

import 'package:collection/collection.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_delegate.dart';

/// 接龍規則，見 docs/specs/sevens-rules.md。
class SevensDelegate extends TurnBasedGameDelegate<SevensState> {
  static const seatCount = 4;

  /// 手牌排序用的花色順序 ♠ ♥ ♣ ♦。
  static const _suitOrder = 'SHCD';

  /// 洗牌與排座位用；傳入固定種子可以重現同一局。
  final Random? _random;

  SevensDelegate({Random? random}) : _random = random;

  static int rankOf(String card) => int.parse(card.substring(1));

  static bool isBotId(String uid) => uid.startsWith('bot_');

  @override
  SevensState initializeGame(Room room) {
    final seats = List<String>.from(room.seats);
    if (room.randomizeSeats) seats.shuffle(_random);
    for (var i = 1; seats.length < seatCount; i++) {
      seats.add('bot_$i');
    }

    final deck = PlayingCard.createDeck(_random).toStringCards();
    final players = <SevensPlayer>[];
    for (var i = 0; i < seats.length; i++) {
      final uid = seats[i];
      final info = room.participants.firstWhereOrNull((p) => p.id == uid);
      final botNumber = isBotId(uid) ? int.parse(uid.substring(4)) : 0;
      final hand = [for (var c = i; c < deck.length; c += seats.length) deck[c]];
      players.add(SevensPlayer(
        uid: uid,
        name: info?.name ?? 'Bot $botNumber',
        avatarNumber: info?.avatarNumber ?? botNumber,
        isBot: isBotId(uid),
        cards: _sortHand(hand),
      ));
    }

    final starterId = players.firstWhere((p) => p.cards.contains('S7')).uid;
    return SevensState(
      participants: players,
      seats: seats,
      currentPlayerId: starterId,
      starterId: starterId,
    );
  }

  List<String> _sortHand(List<String> hand) {
    int key(String c) => _suitOrder.indexOf(c[0]) * 100 + rankOf(c);
    return List.of(hand)..sort((a, b) => key(a).compareTo(key(b)));
  }

  @override
  SevensState processAction(
      Room room, SevensState currentState, String actionName, String participantId, Map<String, dynamic> payload) {
    if (actionName == 'request_restart') {
      return currentState.winner == null ? currentState : _requestRestart(room, currentState, participantId);
    }
    if (currentState.winner != null || currentState.currentPlayerId != participantId) return currentState;

    final index = currentState.participants.indexWhere((p) => p.uid == participantId);
    if (index == -1) return currentState;
    final player = currentState.participants[index];
    final card = payload['card'] as String?;
    if (card == null || !player.cards.contains(card)) return currentState;

    final playable = playableCards(currentState, player.cards);
    final hand = List<String>.from(player.cards)..remove(card);
    final participants = List<SevensPlayer>.from(currentState.participants);

    switch (actionName) {
      case 'play_card':
        if (!playable.contains(card)) return currentState;
        participants[index] = player.copyWith(cards: hand, lastActionWasCover: false);
        return _advance(currentState.copyWith(
          participants: participants,
          tableCards: [...currentState.tableCards, card],
          lastPlayedCard: card,
          lastPlayedById: participantId,
        ));
      case 'cover_card':
        if (playable.isNotEmpty) return currentState;
        participants[index] = player.copyWith(
          cards: hand,
          coveredCards: [...player.coveredCards, card],
          lastActionWasCover: true,
        );
        return _advance(currentState.copyWith(participants: participants));
    }
    return currentState;
  }

  SevensState _requestRestart(Room room, SevensState state, String participantId) {
    final requesters = {...state.restartRequesters, participantId}.toList();
    final humans = state.participants.where((p) => !p.isBot).map((p) => p.uid);
    if (humans.every(requesters.contains)) return initializeGame(room);
    return state.copyWith(restartRequesters: requesters);
  }

  /// 輪到下一位手牌不是空的人；所有人都出完就結束。
  SevensState _advance(SevensState state) {
    final seats = state.seats;
    final current = seats.indexOf(state.currentPlayerId);
    for (var i = 1; i <= seats.length; i++) {
      final uid = seats[(current + i) % seats.length];
      if (_player(state, uid).cards.isNotEmpty) return state.copyWith(currentPlayerId: uid);
    }
    return state.copyWith(winner: ranking(state).first);
  }

  SevensPlayer _player(SevensState state, String uid) => state.participants.firstWhere((p) => p.uid == uid);

  /// [hand] 裡現在能出的牌，順序同 [hand]。
  List<String> playableCards(SevensState state, List<String> hand) {
    if (state.tableCards.isEmpty) return hand.where((c) => c == 'S7').toList();
    return hand.where((card) {
      final rank = rankOf(card);
      final row = state.tableCards.where((c) => c[0] == card[0]).map(rankOf).toList();
      if (row.isEmpty) return rank == 7;
      return rank == row.min - 1 || rank == row.max + 1;
    }).toList();
  }

  /// 蓋牌點數總和。
  int scoreOf(SevensPlayer player) => player.coveredCards.map(rankOf).sum;

  /// 名次：分數少 → 蓋牌張數少 → 輪序上離先手近。
  List<String> ranking(SevensState state) {
    final seats = state.seats;
    final starter = seats.indexOf(state.starterId);
    int distance(String uid) => (seats.indexOf(uid) - starter + seats.length) % seats.length;
    final players = state.seatedPlayersList();
    players.sort((a, b) {
      final byScore = scoreOf(a).compareTo(scoreOf(b));
      if (byScore != 0) return byScore;
      final byCount = a.coveredCards.length.compareTo(b.coveredCards.length);
      if (byCount != 0) return byCount;
      return distance(a.uid).compareTo(distance(b.uid));
    });
    return players.map((p) => p.uid).toList();
  }

  @override
  String? getCurrentPlayer(SevensState state) => state.currentPlayerId;

  @override
  String? getWinner(SevensState state) => state.winner;

  @override
  SevensState stateFromJson(Map<String, dynamic> json) => SevensState.fromJson(json);

  @override
  Map<String, dynamic> stateToJson(SevensState state) => state.toJson();
}

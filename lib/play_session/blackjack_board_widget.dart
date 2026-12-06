import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../audio/audio_controller.dart';
import '../audio/sounds.dart';
import '../debug_connection/connection_debug_overlay.dart';
import '../entities/blackjack_state.dart';
import '../game_internals/blackjack_delegate.dart';
import '../multiplayer/firestore_blackjack_controller.dart';
import '../multiplayer/game_status.dart';
import '../multiplayer/turn_based_game_state.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';
import '../style/confetti.dart';
import '../style/my_button.dart';
import '../widgets/game_table.dart';
import '../widgets/player_avatar_widget.dart';
import 'blackjack_play_area.dart';
import 'game_result_panel.dart';
import 'opponent_seat.dart';
import 'turn_label.dart';

/// 對手座位的位置，見 docs/specs/blackjack-board.md「對手座位」。
enum SeatSlot { right, topRight, topCenter, topLeft, left }

/// 依對手人數，第 1 位（我的下一位）到最後一位各坐哪裡；1–3 位和大老二相同。
List<SeatSlot> blackjackSeatSlots(int opponents) => switch (opponents) {
      1 => [SeatSlot.topCenter],
      2 => [SeatSlot.topCenter, SeatSlot.left],
      3 => [SeatSlot.right, SeatSlot.topCenter, SeatSlot.left],
      4 => [SeatSlot.right, SeatSlot.topRight, SeatSlot.topLeft, SeatSlot.left],
      _ => [SeatSlot.right, SeatSlot.topRight, SeatSlot.topCenter, SeatSlot.topLeft, SeatSlot.left],
    };

/// 從 [before] 到 [after] 有沒有一回合結束（發了新牌，或第 5 回合打完）；[before] 為 null 是第一次顯示，不算。
/// 見 docs/specs/blackjack-board.md「回合結果（停住）」。
bool blackjackRoundEnded(BlackjackState? before, BlackjackState after) {
  if (before == null || after.lastRound.isEmpty) return false;
  return after.round > before.round || (before.winner == null && after.winner != null);
}

/// 停住時畫面用的狀態：每人的牌換成剛結束那回合的牌，都算已停。
BlackjackState blackjackHeldView(BlackjackState state) {
  final cards = {for (final r in state.lastRound) r.uid: r.cards};
  return state.copyWith(participants: [
    for (final p in state.participants) p.copyWith(cards: cards[p.uid] ?? p.cards, stood: true, decision: ''),
  ]);
}

/// 停住那一刻要補播飛牌的人：那回合的牌比畫面上一次顯示的張數 [shownCounts] 多（回合最後一步拿到的牌）。
List<String> blackjackLastCardFlights(Map<String, int> shownCounts, BlackjackState state) => [
      for (final r in state.lastRound)
        if (shownCounts[r.uid] case final shown? when r.cards.length > shown) r.uid,
    ];

/// 21 點的結算列：名次依總分、第 5 回合的牌、總分。見 docs/specs/blackjack-board.md「結算與慶祝」。
List<ResultRow> blackjackResultRows(BlackjackState state, BlackjackDelegate delegate, Set<String>? roomMemberIds) => [
      for (final uid in state.seats)
        if (state.player(uid) case final player)
          ResultRow(
            uid: uid,
            name: player.name,
            rank: delegate.rankOf(state, uid),
            cards: player.cards,
            number: '${player.score}',
            left: hasLeft(uid, roomMemberIds, isBot: player.isBot),
          ),
    ];

/// The Blackjack game: the table, the opponents around it, my hand and the
/// final results. See docs/specs/blackjack-board.md.
class BlackjackBoardWidget extends StatefulWidget {
  /// Same design resolution as Big Two.
  static const Size designSize = Size(896, 414);

  const BlackjackBoardWidget({super.key, this.roomId});

  /// 已開打的線上房間；null 時開單機局。
  final String? roomId;

  @override
  State<BlackjackBoardWidget> createState() => _BlackjackBoardWidgetState();
}

class _BlackjackBoardWidgetState extends State<BlackjackBoardWidget> {
  static const _table = Rect.fromLTWH(104, 64, 688, 344);
  static const _celebrationDuration = Duration(milliseconds: 2000);
  static const _preCelebrationDuration = Duration(milliseconds: 500);
  static const _flyDuration = Duration(milliseconds: 300);
  static const _topColumnWidth = 688 / 3;

  // Design coordinates of where cards fly from and to.
  static const _deck = Offset(500, 102);
  static const _myHand = Offset(448, 340);

  late final FirestoreBlackjackController _gameController;
  late final StreamSubscription _gameStateSubscription;
  final _delegate = BlackjackDelegate();
  late final String _userId;

  bool _duringCelebration = false;

  /// 最新收到的狀態；[_held] 不是 null 時畫面停在它剛結束那回合的結果。
  TurnBasedGameState<BlackjackState>? _latest;
  TurnBasedGameState<BlackjackState>? _held;

  /// Last seen round and card counts; null before the first state.
  int? _shownRound;
  Map<String, int> _shownCounts = {};

  /// Cards flying from the deck: id → player.
  final Map<int, String> _flights = {};
  int _nextFlight = 0;

  @override
  void initState() {
    super.initState();
    final auth = context.read<FirebaseAuth>();
    _userId = auth.currentUser!.uid;
    _gameController = FirestoreBlackjackController(
      firestore: context.read<FirebaseFirestore>(),
      auth: auth,
      settingsController: context.read<SettingsController>(),
      delegate: _delegate,
    );

    _gameStateSubscription = _gameController.gameStateStream.listen((gameState) {
      if (gameState == null) return;
      _onState(gameState);
    });

    final roomId = widget.roomId;
    if (roomId != null) {
      _gameController.joinRoom(roomId);
    } else {
      _gameController.startGame();
    }
  }

  void _onState(TurnBasedGameState<BlackjackState> gameState) {
    if (gameState.customState.participants.isEmpty) return;
    final before = _latest;
    _latest = gameState;
    if (_held != null) return;
    if (blackjackRoundEnded(before?.customState, gameState.customState)) {
      setState(() => _held = gameState);
      blackjackLastCardFlights(_shownCounts, gameState.customState).forEach(_fly);
    } else {
      _show(gameState.customState);
    }
  }

  /// 放開停住的結果，改顯示最新狀態；最新狀態又有更新的回合結果就接著停在那裡。
  void _continue() {
    final held = _held!;
    final latest = _latest!;
    if (blackjackRoundEnded(held.customState, latest.customState)) {
      setState(() => _held = latest);
      return;
    }
    setState(() => _held = null);
    _show(latest.customState);
    final state = latest.customState;
    if (latest.gameStatus == GameStatus.finished &&
        state.participants.any((p) => p.uid == _userId) &&
        _delegate.rankOf(state, _userId) == 1) {
      _celebrate();
    }
  }

  /// 畫面開始顯示 [state]：比對上次顯示的牌數，播發牌動畫。
  void _show(BlackjackState state) {
    final counts = {for (final p in state.participants) p.uid: p.cards.length};
    final newRound = _shownRound != null && state.round != _shownRound;
    if (_shownRound != null) {
      for (final p in state.participants) {
        final before = _shownCounts[p.uid];
        if (newRound || (before != null && p.cards.length > before)) _fly(p.uid);
      }
    }
    _shownRound = state.round;
    _shownCounts = counts;
  }

  void _fly(String playerId) {
    final id = _nextFlight++;
    setState(() => _flights[id] = playerId);
    Future<void>.delayed(_flyDuration, () {
      if (mounted) setState(() => _flights.remove(id));
    });
  }

  @override
  void dispose() {
    _gameStateSubscription.cancel();
    _gameController.dispose();
    super.dispose();
  }

  Future<void> _celebrate() async {
    await Future<void>.delayed(_preCelebrationDuration);
    if (!mounted) return;
    setState(() => _duringCelebration = true);
    context.read<AudioController>().playSfx(SfxType.congrats);
    await Future<void>.delayed(_celebrationDuration);
    if (!mounted) return;
    setState(() => _duringCelebration = false);
  }

  @override
  Widget build(BuildContext context) {
    return ConnectionDebugLayer(
        snapshots: _gameController.connectionSnapshotStream,
        child: StreamBuilder<TurnBasedGameState<BlackjackState>?>(
          stream: _gameController.gameStateStream,
          builder: (context, snapshot) {
            final gameState = snapshot.data;
            if (gameState == null ||
                gameState.gameStatus == GameStatus.matching ||
                gameState.customState.participants.every((p) => p.uid != _userId)) {
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    MyButton.secondary(onPressed: _onLeave, child: Text('leave'.tr())),
                  ],
                ),
              );
            }
            return _gameUI(_held ?? gameState);
          },
        ));
  }

  Offset _slotCenter(SeatSlot slot) => switch (slot) {
        SeatSlot.right => const Offset(844, 180),
        SeatSlot.left => const Offset(52, 180),
        SeatSlot.topLeft => Offset(_table.left + _topColumnWidth * 0.5, 30),
        SeatSlot.topCenter => Offset(_table.left + _topColumnWidth * 1.5, 30),
        SeatSlot.topRight => Offset(_table.left + _topColumnWidth * 2.5, 30),
      };

  Widget _gameUI(TurnBasedGameState<BlackjackState> gameState) {
    final holding = _held != null;
    final state = holding ? blackjackHeldView(gameState.customState) : gameState.customState;
    final settings = context.watch<SettingsController>();
    final onTable = Theme.of(context).extension<GameTableColors>()!.onTable;
    final me = state.player(_userId);
    final deciding = gameState.gameStatus == GameStatus.playing && !me.stood && me.decision.isEmpty;
    final opponents = _orderedOpponents(state);
    final slots = blackjackSeatSlots(opponents.length);
    final slotOf = {for (final (i, uid) in opponents.indexed) uid: slots[i]};

    Widget seat(SeatSlot slot, String uid) {
      final child = OpponentSeat.blackjack(
        player: state.player(uid),
        revealed: holding,
        direction: slot == SeatSlot.left || slot == SeatSlot.right ? Axis.vertical : Axis.horizontal,
      );
      return switch (slot) {
        SeatSlot.right => Positioned(right: 8, top: 120, width: 88, child: child),
        SeatSlot.left => Positioned(left: 8, top: 120, width: 88, child: child),
        _ => Positioned(
            left: _slotCenter(slot).dx - _topColumnWidth / 2,
            top: 0,
            width: _topColumnWidth,
            height: 60,
            child: Center(child: child),
          ),
      };
    }

    return Stack(
      children: [
        Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: BlackjackBoardWidget.designSize.width,
              height: BlackjackBoardWidget.designSize.height,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: _table,
                    child: GameTable(
                      child: !holding && gameState.gameStatus == GameStatus.finished
                          ? Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: GameResultPanel(
                                  rows: blackjackResultRows(state, _delegate, gameState.roomMemberIds),
                                  myId: _userId,
                                  restartRequested: state.restartRequesters.length,
                                  restartTotal: state.participants.where((p) => !p.isBot).length,
                                  onRestart: _gameController.restart,
                                  onLeave: _onLeave,
                                ),
                              ),
                            )
                          : BlackjackPlayArea(
                              state: state,
                              myId: _userId,
                              onHit: _gameController.hit,
                              onStand: _gameController.stand,
                              onContinue: holding ? _continue : null,
                            ),
                    ),
                  ),
                  for (final (i, uid) in opponents.indexed) seat(slots[i], uid),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    width: 88,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PlayerAvatarWidget(avatarNumber: settings.playerAvatarNumber.value, size: 40),
                        const SizedBox(height: 4),
                        TurnLabel(isMyTurn: deciding),
                        Text(
                          'blackjack.my_score'.tr(args: ['${me.score}']),
                          style: TextStyle(color: onTable, fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  for (final MapEntry(key: id, value: playerId) in _flights.entries)
                    TweenAnimationBuilder<double>(
                      key: ValueKey(('flight', id)),
                      tween: Tween(begin: 0, end: 1),
                      duration: _flyDuration,
                      curve: Curves.easeOut,
                      builder: (context, t, child) {
                        final to = slotOf[playerId] == null ? _myHand : _slotCenter(slotOf[playerId]!);
                        final at = Offset.lerp(_deck, to, t)!;
                        return Positioned(left: at.dx - 15, top: at.dy - 22, child: child!);
                      },
                      child: IgnorePointer(
                        child: Image.asset(settings.currentCardThemeManager.cardBackImagePath, width: 30, height: 44),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
        SizedBox.expand(
          child: Visibility(
            visible: _duringCelebration,
            child: IgnorePointer(child: Confetti(isStopped: !_duringCelebration)),
          ),
        ),
      ],
    );
  }

  /// Opponents in seat order starting from the player after me.
  List<String> _orderedOpponents(BlackjackState state) {
    final seats = state.seats;
    final mine = seats.indexOf(_userId);
    return [for (var i = 1; i < seats.length; i++) seats[(mine + i) % seats.length]];
  }

  void _onLeave() {
    _gameController.leaveRoom();
    GoRouter.of(context).go('/');
  }
}

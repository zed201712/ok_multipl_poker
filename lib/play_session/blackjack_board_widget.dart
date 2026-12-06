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
import '../widgets/card_container.dart';
import '../widgets/game_table.dart';
import '../widgets/player_avatar_widget.dart';
import 'blackjack_play_area.dart';
import 'game_result_panel.dart';
import 'opponent_seat.dart';
import 'sevens_table_grid.dart';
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

/// 剛結束那一回合的結果：每人的牌、點數、有沒有 +1。見 docs/specs/blackjack-board.md「回合結果」。
class BlackjackRoundResult extends StatelessWidget {
  static Key rowKey(String uid) => ValueKey('blackjack_round_$uid');

  final BlackjackState state;

  const BlackjackRoundResult({required this.state, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<GameTableColors>()!;
    final textStyle = theme.textTheme.bodyLarge?.copyWith(color: colors.onTable, fontWeight: FontWeight.w600);
    final nobody = state.lastRound.every((r) => !r.scored);

    return CardContainer(
      color: colors.table,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('blackjack.round_result'.tr(args: ['${state.round - 1}']), style: textStyle),
          if (nobody) Text('blackjack.no_one_scored'.tr(), style: textStyle),
          const SizedBox(height: 8),
          for (final r in state.lastRound)
            Container(
              key: rowKey(r.uid),
              width: 360,
              margin: const EdgeInsets.symmetric(vertical: 2),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                border: Border.all(color: r.scored ? colors.currentTurn : Colors.transparent, width: 2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Row(
                children: [
                  SizedBox(width: 96, child: Text(state.player(r.uid).name, style: textStyle, overflow: TextOverflow.ellipsis)),
                  Expanded(
                    child: Wrap(spacing: 2, runSpacing: 2, children: [for (final c in r.cards) SevensCardFace(card: c)]),
                  ),
                  SizedBox(
                    width: 64,
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerRight,
                      child: Text(
                        BlackjackDelegate.isBust(r.cards)
                            ? 'blackjack.bust_points'.tr(args: ['${BlackjackDelegate.pointsOf(r.cards)}'])
                            : '${BlackjackDelegate.pointsOf(r.cards)}',
                        style: textStyle,
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 40,
                    child: r.scored
                        ? Text('+1', textAlign: TextAlign.end, style: textStyle?.copyWith(color: colors.currentTurn))
                        : null,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// The Blackjack game: the table, the opponents around it, my hand, the
/// round results and the final results. See docs/specs/blackjack-board.md.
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
  static const _roundResultDuration = Duration(milliseconds: 2000);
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
  GameStatus _previousGameStatus = GameStatus.idle;

  /// The state the round result shows, while it is up.
  BlackjackState? _roundResult;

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
      _previousGameStatus = gameState.gameStatus;
    });

    final roomId = widget.roomId;
    if (roomId != null) {
      _gameController.joinRoom(roomId);
    } else {
      _gameController.startGame();
    }
  }

  void _onState(TurnBasedGameState<BlackjackState> gameState) {
    final state = gameState.customState;
    if (state.participants.isEmpty) return;
    if (_previousGameStatus == GameStatus.playing && gameState.gameStatus == GameStatus.finished) {
      if (state.participants.any((p) => p.uid == _userId) && _delegate.rankOf(state, _userId) == 1) _celebrate();
    }

    final counts = {for (final p in state.participants) p.uid: p.cards.length};
    final newRound = _shownRound != null && state.round != _shownRound;
    if (_shownRound != null) {
      for (final p in state.participants) {
        final before = _shownCounts[p.uid];
        if (newRound || (before != null && p.cards.length > before)) _fly(p.uid);
      }
    }
    if (newRound && gameState.gameStatus == GameStatus.playing && state.round > _shownRound!) _showRoundResult(state);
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

  Future<void> _showRoundResult(BlackjackState state) async {
    setState(() => _roundResult = state);
    await Future<void>.delayed(_roundResultDuration);
    if (!mounted || _roundResult != state) return;
    setState(() => _roundResult = null);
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
            return _gameUI(gameState);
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
    final state = gameState.customState;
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
                      child: gameState.gameStatus == GameStatus.finished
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
                          : Stack(
                              children: [
                                BlackjackPlayArea(
                                  state: state,
                                  myId: _userId,
                                  onHit: _gameController.hit,
                                  onStand: _gameController.stand,
                                ),
                                if (_roundResult case final shown?)
                                  Positioned.fill(
                                    child: AbsorbPointer(
                                      child: Center(
                                        child: FittedBox(fit: BoxFit.scaleDown, child: BlackjackRoundResult(state: shown)),
                                      ),
                                    ),
                                  ),
                              ],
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

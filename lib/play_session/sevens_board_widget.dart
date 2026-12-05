import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../debug_connection/connection_debug_overlay.dart';
import '../audio/audio_controller.dart';
import '../audio/sounds.dart';
import '../entities/sevens_player.dart';
import '../entities/sevens_state.dart';
import '../game_internals/playing_card.dart';
import '../game_internals/sevens_delegate.dart';
import '../multiplayer/firestore_sevens_controller.dart';
import '../multiplayer/game_status.dart';
import '../multiplayer/turn_based_game_state.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';
import '../style/confetti.dart';
import '../style/my_button.dart';
import '../widgets/game_table.dart';
import '../widgets/player_avatar_widget.dart';
import 'discard_pile_dialog.dart';
import 'opponent_seat.dart';
import 'sevens_play_area.dart';
import 'sevens_result_panel.dart';
import 'turn_label.dart';

/// The Sevens game: matching, the table with the four rows, the opponents
/// around it, my hand and the results. See docs/specs/sevens-board.md.
class SevensBoardWidget extends StatefulWidget {
  /// Same design resolution as Big Two.
  static const Size designSize = Size(896, 414);

  const SevensBoardWidget({super.key});

  @override
  State<SevensBoardWidget> createState() => _SevensBoardWidgetState();
}

class _SevensBoardWidgetState extends State<SevensBoardWidget> {
  static const _table = Rect.fromLTWH(104, 64, 688, 344);
  static const _celebrationDuration = Duration(milliseconds: 2000);
  static const _preCelebrationDuration = Duration(milliseconds: 500);
  static const _flyDuration = Duration(milliseconds: 300);

  // Design coordinates of where cards fly from and to.
  static const _topSeat = Offset(448, 30);
  static const _leftSeat = Offset(52, 180);
  static const _rightSeat = Offset(844, 180);
  static const _myHand = Offset(448, 340);
  static const _myCoveredCount = Offset(52, 390);

  late final FirestoreSevensController _gameController;
  late final StreamSubscription _gameStateSubscription;
  final _delegate = SevensDelegate();
  late final String _userId;

  bool _duringCelebration = false;
  GameStatus _previousGameStatus = GameStatus.idle;
  _LocalMatchStatus _localMatchStatus = _LocalMatchStatus.idle;

  /// How many cards I had covered when last seen; null before the first state.
  int? _shownCoveredCount;
  int _coverFlights = 0;

  @override
  void initState() {
    super.initState();
    final auth = context.read<FirebaseAuth>();
    _userId = auth.currentUser!.uid;
    _gameController = FirestoreSevensController(
      firestore: context.read<FirebaseFirestore>(),
      auth: auth,
      settingsController: context.read<SettingsController>(),
      delegate: _delegate,
    );

    _gameStateSubscription = _gameController.gameStateStream.listen((gameState) {
      if (gameState == null) return;
      if (mounted && _localMatchStatus == _LocalMatchStatus.waiting) {
        setState(() => _localMatchStatus = _LocalMatchStatus.inRoom);
      } else if (_isGameReady(gameState)) {
        _localMatchStatus = _LocalMatchStatus.idle;
      }
      if (_previousGameStatus == GameStatus.playing && gameState.gameStatus == GameStatus.finished) {
        _celebrate();
      }
      _previousGameStatus = gameState.gameStatus;
    });
  }

  @override
  void dispose() {
    _gameStateSubscription.cancel();
    _gameController.dispose();
    super.dispose();
  }

  bool _isGameReady(TurnBasedGameState<SevensState>? gameState) =>
      gameState != null && gameState.gameStatus != GameStatus.matching;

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
        child: StreamBuilder<TurnBasedGameState<SevensState>?>(
      stream: _gameController.gameStateStream,
      builder: (context, snapshot) {
        final gameState = snapshot.data;
        if (!_isGameReady(gameState) || gameState!.customState.participants.every((p) => p.uid != _userId)) {
          return Center(
            child: switch (_localMatchStatus) {
              _LocalMatchStatus.idle => _matchIdleUI(),
              _LocalMatchStatus.waiting => _matchWaitingUI(),
              _LocalMatchStatus.inRoom => _roomMatchingUI(),
            },
          );
        }
        return _gameUI(gameState);
      },
    ));
  }

  Widget _gameUI(TurnBasedGameState<SevensState> gameState) {
    final state = gameState.customState;
    final settings = context.watch<SettingsController>();
    final me = state.participants.firstWhere((p) => p.uid == _userId);
    final isMyTurn = gameState.gameStatus == GameStatus.playing && state.currentPlayerId == _userId;
    final opponents = _orderedOpponents(state);

    // My cover flies to the count under my avatar; not on the first state.
    final covered = me.coveredCards.length;
    if (_shownCoveredCount != null && covered > _shownCoveredCount!) _coverFlights++;
    _shownCoveredCount = covered;

    Offset seatOf(String playerId) {
      final seat = opponents.indexWhere((p) => p.uid == playerId);
      return switch (seat) { 0 => _topSeat, 1 => _leftSeat, 2 => _rightSeat, _ => _myHand };
    }

    return Stack(
      children: [
        Center(
          child: FittedBox(
            fit: BoxFit.contain,
            child: SizedBox(
              width: SevensBoardWidget.designSize.width,
              height: SevensBoardWidget.designSize.height,
              child: Stack(
                children: [
                  Positioned.fromRect(
                    rect: _table,
                    child: GameTable(
                      child: gameState.gameStatus == GameStatus.finished
                          ? Center(
                              child: FittedBox(
                                fit: BoxFit.scaleDown,
                                child: SevensResultPanel(
                                  state: state,
                                  delegate: _delegate,
                                  onRestart: _gameController.restart,
                                  onLeave: _onEnd,
                                ),
                              ),
                            )
                          : SevensPlayArea(
                              state: state,
                              myId: _userId,
                              onPlay: _gameController.playCard,
                              onCover: _gameController.coverCard,
                              flyFrom: (playerId) => seatOf(playerId) - _table.topLeft,
                            ),
                    ),
                  ),
                  if (opponents.isNotEmpty)
                    Positioned(
                      left: 0, right: 0, top: 0, height: 60,
                      child: Center(child: _seat(state, opponents[0], Axis.horizontal)),
                    ),
                  if (opponents.length > 1)
                    Positioned(left: 8, top: 120, width: 88, child: _seat(state, opponents[1], Axis.vertical)),
                  if (opponents.length > 2)
                    Positioned(right: 8, top: 120, width: 88, child: _seat(state, opponents[2], Axis.vertical)),
                  Positioned(
                    left: 8, bottom: 8, width: 88,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        PlayerAvatarWidget(avatarNumber: settings.playerAvatarNumber.value, size: 40),
                        const SizedBox(height: 4),
                        TurnLabel(isMyTurn: isMyTurn),
                        _myCoveredSummary(me),
                      ],
                    ),
                  ),
                  if (_coverFlights > 0)
                    TweenAnimationBuilder<double>(
                      key: ValueKey(('cover', _coverFlights)),
                      tween: Tween(begin: 0, end: 1),
                      duration: _flyDuration,
                      curve: Curves.easeOut,
                      builder: (context, t, child) {
                        final at = Offset.lerp(_myHand, _myCoveredCount, t)!;
                        return Positioned(
                          left: at.dx - 15,
                          top: at.dy - 22,
                          child: Opacity(opacity: t < 1 ? 1 : 0, child: child),
                        );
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

  /// 「蓋 2｜5 分」under my avatar; tap to see my covered cards.
  Widget _myCoveredSummary(SevensPlayer me) {
    final onTable = Theme.of(context).extension<GameTableColors>()!.onTable;
    final text = Text(
      'sevens.my_covered'.tr(args: ['${me.coveredCards.length}', '${_delegate.scoreOf(me)}']),
      style: TextStyle(color: onTable, fontSize: 12, fontWeight: FontWeight.bold),
    );
    if (me.coveredCards.isEmpty) return text;
    return InkWell(
      onTap: () => showDialog<void>(
        context: context,
        builder: (context) => DiscardPileDialog(
          cards: me.coveredCards.toPlayingCards(),
          title: 'sevens.my_covered_cards'.tr(),
        ),
      ),
      child: text,
    );
  }

  /// Opponents in Big Two's seat order: top, left, right.
  List<SevensPlayer> _orderedOpponents(SevensState state) {
    final seats = state.seats;
    final mine = seats.indexOf(_userId);
    final others = [
      for (var i = 1; i < seats.length; i++) state.participants.firstWhere((p) => p.uid == seats[(mine + i) % seats.length]),
    ];
    if (others.length == 3) return [others[1], others[2], others[0]];
    return others;
  }

  Widget _seat(SevensState state, SevensPlayer player, Axis direction) => OpponentSeat.sevens(
        player: player,
        isCurrentTurn: state.winner == null && player.uid == state.currentPlayerId,
        direction: direction,
      );

  Future<void> _onMatchRoom() async {
    setState(() => _localMatchStatus = _LocalMatchStatus.waiting);
    await _gameController.matchRoom();
  }

  void _onLeave() {
    _localMatchStatus = _LocalMatchStatus.idle;
    _gameController.leaveRoom();
    GoRouter.of(context).go('/');
  }

  void _onEnd() {
    _localMatchStatus = _LocalMatchStatus.idle;
    _gameController.endRoom();
    GoRouter.of(context).go('/');
  }

  Widget _matchIdleUI() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('ready'.tr()),
          const SizedBox(height: 20),
          MyButton(onPressed: _onMatchRoom, child: Text('match_room'.tr())),
          const SizedBox(height: 20),
          MyButton.secondary(onPressed: _onLeave, child: Text('leave'.tr())),
        ],
      );

  Widget _matchWaitingUI() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('game.matching_status'.tr(args: [_gameController.participantCount().toString()])),
          const CircularProgressIndicator(),
        ],
      );

  Widget _roomMatchingUI() => Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('game.matching_status'.tr(args: [_gameController.participantCount().toString()])),
          const SizedBox(height: 20),
          MyButton(onPressed: _gameController.startGame, child: Text('start'.tr())),
          const SizedBox(height: 20),
          MyButton.secondary(onPressed: _onLeave, child: Text('leave'.tr())),
        ],
      );
}

enum _LocalMatchStatus {
  idle, // 尚未按配對
  waiting, // 已送出配對請求，等待 Firestore
  inRoom, // 已有 SevensState
}

import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:collection/collection.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';
import 'package:ok_multipl_poker/entities/sevens_player.dart';
import 'package:ok_multipl_poker/entities/sevens_state.dart';
import 'package:ok_multipl_poker/game_internals/sevens_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/multiplayer/sevens_ai/sevens_ai.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/bot_game_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/game_play_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/online_multiplayer_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import '../entities/participant_info.dart';
import 'BotContext.dart';
import 'game_status.dart';

/// 接龍的控制器：送出動作、建立電腦玩家，見 docs/specs/sevens-rules.md「控制器」。
class FirestoreSevensController {
  static const _botDelay = Duration(milliseconds: 300);

  late final Stream<TurnBasedGameState<SevensState>?> gameStateStream;

  /// 除錯視窗看到的完整狀態，見 docs/specs/debug-connection.md。
  Stream<ConnectionSnapshot> get connectionSnapshotStream => _gameController.connectionSnapshotStream;

  late final FirestoreTurnBasedGameController<SevensState> _gameController;
  final SevensDelegate _delegate;

  /// 單機的 3 個電腦玩家，由 [_botContext] 驅動。
  final List<SevensAI> _bots = [];
  late final BotContext<SevensState> _botContext;

  /// 線上時房主替補位的電腦玩家決定動作。
  late final SevensAI _onlineBot;
  StreamSubscription? _onlineBotSubscription;
  bool _isOnlineBotPending = false;
  bool _isDisposed = false;

  late GamePlayStrategy _gamePlayStrategy;

  FirestoreSevensController({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    required SettingsController settingsController,
    required SevensDelegate delegate,
  }) : _delegate = delegate {
    _gameController = FirestoreTurnBasedGameController<SevensState>(
      store: firestore,
      auth: auth,
      delegate: _delegate,
      settingsController: settingsController,
    );
    gameStateStream = _gameController.gameStateStream;

    final botsInfo = <ParticipantInfo>[];
    for (int i = 1; i <= 3; i++) {
      final aiUserId = 'bot_$i';
      botsInfo.add(ParticipantInfo(id: aiUserId, name: 'Bot $i', avatarNumber: i));
      _bots.add(SevensAI(
        aiUserId: aiUserId,
        delegate: _delegate,
        onAction: (newState) => _botContext.updateStateAndAddStream(newState),
      ));
    }

    _botContext = BotContext<SevensState>(
      userInfo: ParticipantInfo(
        id: auth.currentUser!.uid,
        name: settingsController.playerName.value,
        avatarNumber: settingsController.playerAvatarNumber.value,
      ),
      botsInfo: botsInfo,
      controller: _gameController,
      delegate: _delegate,
      initialCustomState: SevensState(participants: [], seats: [], currentPlayerId: '', starterId: ''),
      onBotsAction: (gameState, roomState) {
        for (final bot in _bots) {
          if (gameState.currentPlayerId == bot.aiUserId) bot.updateState(gameState, roomState);
        }
      },
    );

    _onlineBot = SevensAI(aiUserId: '', delegate: _delegate, onAction: (_) {});
    _onlineBotSubscription = _gameController.gameStateStream.listen(_driveOnlineBot);

    _gamePlayStrategy = OnlineMultiplayerStrategy<SevensState>(_gameController);
  }

  /// 線上且自己是房主時：輪到電腦玩家就等 300 ms，再以它的身分套用動作。
  void _driveOnlineBot(TurnBasedGameState<SevensState>? gameState) {
    if (_isOnlineBotPending || _gamePlayStrategy is! OnlineMultiplayerStrategy) return;
    if (gameState?.gameStatus != GameStatus.playing || !_gameController.isCurrentUserManager()) return;
    final botId = _currentBot(gameState!.customState)?.uid;
    if (botId == null) return;

    _isOnlineBotPending = true;
    Future.delayed(_botDelay, () {
      _isOnlineBotPending = false;
      if (_isDisposed) return;
      final latest = _gameController.getCustomGameState();
      final bot = latest == null ? null : _currentBot(latest);
      if (bot == null || bot.uid != botId || bot.cards.isEmpty) return;
      final (action, card) = _onlineBot.decide(latest!, bot);
      _gameController.applyActionAs(botId, action, {'card': card});
    });
  }

  SevensPlayer? _currentBot(SevensState state) =>
      state.winner != null ? null : state.participants.firstWhereOrNull((p) => p.uid == state.currentPlayerId && p.isBot);

  /// 遊戲桌帶著房號進來時進入這間已開打的房，見 docs/specs/room.md「進入點」。
  void joinRoom(String roomId) {
    _gameController.setRoomId(roomId);
  }

  Future<void> leaveRoom() async {
    await _gamePlayStrategy.leaveRoom();
  }

  Future<void> endRoom() async {
    await _gamePlayStrategy.endRoom();
  }

  /// 請求重開；所有真人都請求後重新開局，電腦玩家不用請求。
  Future<void> restart() async {
    await _gamePlayStrategy.restart();
  }

  Future<void> startGame() async {
    if (participantCount() <= 1) {
      await _gameController.leaveRoom();
      final botStrategy = BotGameStrategy<SevensState>(_botContext);
      _gamePlayStrategy = botStrategy;
      await botStrategy.matchRoom(); // 初始化 Bot 房間
    }
    await _gamePlayStrategy.startGame();
  }

  Future<void> playCard(String card) async {
    await _gamePlayStrategy.sendGameAction('play_card', payload: {'card': card});
  }

  Future<void> coverCard(String card) async {
    await _gamePlayStrategy.sendGameAction('cover_card', payload: {'card': card});
  }

  SevensState? getCustomGameState() {
    return _gameController.getCustomGameState();
  }

  int participantCount() {
    return _gameController.roomStateController.roomStateStream.value?.room?.participants.length ?? 0;
  }

  void dispose() {
    _isDisposed = true;
    _onlineBotSubscription?.cancel();
    _gameController.dispose();
    for (final bot in _bots) {
      bot.dispose();
    }
    _bots.clear();
  }
}

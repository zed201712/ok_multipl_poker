import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:ok_multipl_poker/debug_connection/connection_snapshot.dart';
import 'package:ok_multipl_poker/entities/blackjack_state.dart';
import 'package:ok_multipl_poker/game_internals/blackjack_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/blackjack_ai/blackjack_ai.dart';
import 'package:ok_multipl_poker/multiplayer/firestore_turn_based_game_controller.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/bot_game_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/game_play_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/strategy/online_multiplayer_strategy.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';
import 'package:ok_multipl_poker/settings/settings.dart';

import '../entities/participant_info.dart';
import 'BotContext.dart';

/// 21 點的控制器：送出動作、單機的電腦玩家，見 docs/specs/blackjack-rules.md「控制器」。
class FirestoreBlackjackController {
  /// 單機的電腦玩家人數。
  static const _botCount = 1;

  late final Stream<TurnBasedGameState<BlackjackState>?> gameStateStream;

  /// 除錯視窗看到的完整狀態，見 docs/specs/debug-connection.md。
  Stream<ConnectionSnapshot> get connectionSnapshotStream => _gameController.connectionSnapshotStream;

  late final FirestoreTurnBasedGameController<BlackjackState> _gameController;

  /// 單機的電腦玩家，由 [_botContext] 驅動；線上不補電腦玩家。
  final List<BlackjackAI> _bots = [];
  late final BotContext<BlackjackState> _botContext;

  late GamePlayStrategy _gamePlayStrategy;

  FirestoreBlackjackController({
    required FirebaseFirestore firestore,
    required FirebaseAuth auth,
    required SettingsController settingsController,
    required BlackjackDelegate delegate,
  }) {
    _gameController = FirestoreTurnBasedGameController<BlackjackState>(
      store: firestore,
      auth: auth,
      delegate: delegate,
      settingsController: settingsController,
    );
    gameStateStream = _gameController.gameStateStream;

    final botsInfo = <ParticipantInfo>[];
    for (int i = 1; i <= _botCount; i++) {
      final aiUserId = 'bot_$i';
      botsInfo.add(ParticipantInfo(id: aiUserId, name: 'Bot $i', avatarNumber: i));
      // 套用在 BotContext 當下的狀態上，不會蓋掉使用者在電腦玩家思考時做的決定。
      _bots.add(BlackjackAI(
        aiUserId: aiUserId,
        onAction: (action) => _botContext.sendAction(action, playerId: aiUserId),
      ));
    }

    _botContext = BotContext<BlackjackState>(
      userInfo: ParticipantInfo(
        id: auth.currentUser!.uid,
        name: settingsController.playerName.value,
        avatarNumber: settingsController.playerAvatarNumber.value,
      ),
      botsInfo: botsInfo,
      controller: _gameController,
      delegate: delegate,
      initialCustomState: BlackjackState(participants: [], seats: [], deck: [], round: 1),
      onBotsAction: (gameState, roomState) {
        for (final bot in _bots) {
          bot.updateState(gameState);
        }
      },
    );

    _gamePlayStrategy = OnlineMultiplayerStrategy<BlackjackState>(_gameController);
  }

  /// 遊戲桌帶著房號進來時進入這間已開打的房，見 docs/specs/room.md「進入點」。
  void joinRoom(String roomId) {
    _gameController.setRoomId(roomId);
  }

  Future<void> leaveRoom() async {
    await _gamePlayStrategy.leaveRoom();
  }

  /// 請求重開；所有真人都請求後重新開局，電腦玩家不用請求。
  Future<void> restart() async {
    await _gamePlayStrategy.restart();
  }

  Future<void> startGame() async {
    if (participantCount() <= 1) {
      await _gameController.leaveRoom();
      final botStrategy = BotGameStrategy<BlackjackState>(_botContext);
      _gamePlayStrategy = botStrategy;
      await botStrategy.matchRoom(); // 初始化 Bot 房間
    }
    await _gamePlayStrategy.startGame();
  }

  /// 回傳有沒有送出。
  Future<bool> hit() => _gamePlayStrategy.sendGameAction('hit');

  /// 回傳有沒有送出。
  Future<bool> stand() => _gamePlayStrategy.sendGameAction('stand');

  BlackjackState? getCustomGameState() {
    return _gameController.getCustomGameState();
  }

  int participantCount() {
    return _gameController.roomStateController.roomStateStream.value?.room?.participants.length ?? 0;
  }

  void dispose() {
    _gameController.dispose();
    for (final bot in _bots) {
      bot.dispose();
    }
    _bots.clear();
  }
}

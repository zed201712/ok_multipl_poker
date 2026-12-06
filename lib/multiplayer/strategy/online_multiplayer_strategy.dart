import '../../firestore_log/firestore_log.dart';
import '../firestore_turn_based_game_controller.dart';
import '../turn_based_game_state.dart';
import 'game_play_strategy.dart';

class OnlineMultiplayerStrategy<T extends TurnBasedCustomState> implements GamePlayStrategy {
  final FirestoreTurnBasedGameController<T> _gameController;

  OnlineMultiplayerStrategy(this._gameController);

  @override
  Future<void> startGame() async {
    await _gameController.startGame();
  }

  @override
  Future<void> restart() async {
    logFirestoreSessionStart('restart');
    _gameController.sendGameAction('request_restart');
  }

  @override
  Future<void> leaveRoom() async {
    await _gameController.leaveRoom();
  }

  @override
  Future<bool> sendGameAction(String action, {Map<String, dynamic>? payload}) {
    return _gameController.sendGameAction(action, payload: payload);
  }
}

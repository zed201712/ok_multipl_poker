abstract class GamePlayStrategy {
  Future<void> startGame();
  Future<void> restart();
  Future<void> leaveRoom();
  Future<void> sendGameAction(String action, {Map<String, dynamic>? payload});
}

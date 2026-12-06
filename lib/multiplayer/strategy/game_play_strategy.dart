abstract class GamePlayStrategy {
  Future<void> startGame();
  Future<void> restart();
  Future<void> leaveRoom();
  /// 回傳有沒有送出。
  Future<bool> sendGameAction(String action, {Map<String, dynamic>? payload});
}

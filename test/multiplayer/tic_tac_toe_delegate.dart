import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_delegate.dart';
import 'package:ok_multipl_poker/multiplayer/turn_based_game_state.dart';

// 1. 定義遊戲狀態物件
class TicTacToeState implements TurnBasedCustomState {
  // 3x3 的遊戲板，'X', 'O', 或 '' (空)
  final List<String> board;
  @override
  final String? winner;
  @override
  final String currentPlayerId;
  final List<String> restartRequesters;
  final List<String> playerIds;

  TicTacToeState({required this.board, this.winner, this.restartRequesters = const [], this.playerIds = const [], this.currentPlayerId = ''});

  // 工廠建構子，用於從 JSON 建立物件
  factory TicTacToeState.fromJson(Map<String, dynamic> json) {
    return TicTacToeState(
      board: List<String>.from(json['board']),
      winner: json['winner'],
      restartRequesters: json['restartRequesters'] != null ? List<String>.from(json['restartRequesters']) : [],
      playerIds: json['playerIds'] != null ? List<String>.from(json['playerIds']) : [],
    );
  }

  // 將物件轉換為 JSON 的方法
  Map<String, dynamic> toJson() {
    return {
      'board': board,
      'winner': winner,
      'restartRequesters': restartRequesters,
      'playerIds': playerIds,
    };
  }
}


// 2. 實現遊戲規則
class TicTacToeDelegate extends TurnBasedGameDelegate<TicTacToeState> {

  // 從 JSON 還原遊戲狀態
  @override
  TicTacToeState stateFromJson(Map<String, dynamic> json) {
    return TicTacToeState.fromJson(json);
  }

  // 將遊戲狀態轉換為 JSON
  @override
  Map<String, dynamic> stateToJson(TicTacToeState state) {
    return state.toJson();
  }

  // 開始新遊戲，回傳初始狀態
  @override
  TicTacToeState initializeGame(Room room) {
    final seats = room.randomizeSeats ? (room.seats..shuffle()) : room.seats;
    return _initializeGame(seats);
  }

  TicTacToeState _initializeGame(List<String> playerIds) {
    // 建立一個 3x3 的空遊戲板
    return TicTacToeState(board: List.filled(9, ''), winner: null, restartRequesters: [], playerIds: playerIds);
  }

  // 處理玩家的動作（例如，下棋）
  @override
  TicTacToeState processAction(Room room, TicTacToeState currentState, String actionName,
      String participantId, Map<String, dynamic> payload) {
    if (actionName == 'request_restart') {
      final newRequesters = List<String>.from(currentState.restartRequesters);
      if (!newRequesters.contains(participantId)) {
        newRequesters.add(participantId);
      }

      // 檢查是否所有玩家都已請求重新開始
      if (currentState.playerIds.isNotEmpty && newRequesters.length >= currentState.playerIds.length) {
        return _initializeGame(currentState.playerIds); // 重置遊戲
      }

      return TicTacToeState(
        board: currentState.board,
        winner: currentState.winner,
        restartRequesters: newRequesters,
        playerIds: currentState.playerIds,
      );
    }

    // 遊戲結束後或非目前玩家，則不處理動作
    if (currentState.winner != null || participantId != getCurrentPlayer(currentState)) {
      return currentState; // 動作無效，回傳原狀態
    }

    if (actionName == 'place_mark') {
      int index = payload['index'] as int;
      // 如果該位置不是空的，則動作無效
      if (currentState.board[index].isNotEmpty) {
        return currentState;
      }

      final newBoard = List<String>.from(currentState.board);
      // 根據玩家順序決定是 'X' 還是 'O'
      final mark = currentState.playerIds.indexOf(participantId) == 0 ? 'X' : 'O';
      newBoard[index] = mark;

      String? winner = _checkWinner(newBoard);

      return TicTacToeState(
        board: newBoard,
        winner: winner,
        restartRequesters: currentState.restartRequesters,
        playerIds: currentState.playerIds,
      );
    }
    return currentState;
  }

  // 取得現在輪到的玩家
  @override
  String getCurrentPlayer(TicTacToeState state) {
    if (getWinner(state) != null) return ''; // 遊戲結束
    if (state.playerIds.length < 2) return ''; // 玩家不足

    // 計算 'X' 和 'O' 的數量來決定輪到誰
    int xCount = state.board.where((m) => m == 'X').length;
    int oCount = state.board.where((m) => m == 'O').length;

    return xCount > oCount ? state.playerIds[1] : state.playerIds[0];
  }

  // 取得贏家
  @override
  String? getWinner(TicTacToeState state) {
    return state.winner;
  }

  // (輔助方法，檢查贏家)
  String? _checkWinner(List<String> board) {
    const List<List<int>> winningLines = [
      [0, 1, 2], [3, 4, 5], [6, 7, 8], // rows
      [0, 3, 6], [1, 4, 7], [2, 5, 8], // columns
      [0, 4, 8], [2, 4, 6] // diagonals
    ];

    for (var line in winningLines) {
      final first = board[line[0]];
      if (first.isNotEmpty && first == board[line[1]] && first == board[line[2]]) {
        return first; // 回傳 'X' 或 'O'
      }
    }

    if (!board.contains('')) {
      return 'DRAW';
    }

    return null;
  }
}

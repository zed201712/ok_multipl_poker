import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../style/app_theme.dart';
import '../style/my_button.dart';
import '../widgets/card_container.dart';
import '../widgets/game_table.dart';
import 'sevens_table_grid.dart';

/// 結算面板的一列：一位玩家的名次、翻開的牌與數字。見 docs/specs/result-panel.md。
class ResultRow {
  final String uid;
  final String name;

  /// 1 是贏家；同名次可以有好幾個人。
  final int rank;
  final List<String> cards;

  /// 右邊的數字（分數、剩幾張）；null 不顯示。
  final String? number;
  final bool left;

  const ResultRow({
    required this.uid,
    required this.name,
    required this.rank,
    this.cards = const [],
    this.number,
    this.left = false,
  });
}

/// 在牌局裡但已不在房間成員裡的真人算已離開；單機模式（[roomMemberIds] 為 null）沒有人離開。
bool hasLeft(String uid, Set<String>? roomMemberIds, {bool isBot = false}) =>
    roomMemberIds != null && !isBot && !roomMemberIds.contains(uid);

/// 名次小的在前；同名次自己在前；其餘保持原順序。
List<ResultRow> orderForViewer(List<ResultRow> rows, String myId) {
  final indexed = rows.indexed.toList()
    ..sort((a, b) {
      final (ia, ra) = a;
      final (ib, rb) = b;
      if (ra.rank != rb.rank) return ra.rank.compareTo(rb.rank);
      if ((ra.uid == myId) != (rb.uid == myId)) return ra.uid == myId ? -1 : 1;
      return ia.compareTo(ib);
    });
  return [for (final (_, row) in indexed) row];
}

/// 三款遊戲共用的結算面板。見 docs/specs/result-panel.md。
class GameResultPanel extends StatelessWidget {
  static Key rowKey(String uid) => ValueKey('result_$uid');

  final List<ResultRow> rows;
  final String myId;
  final int restartRequested;
  final int restartTotal;
  final VoidCallback onRestart;
  final VoidCallback onLeave;

  const GameResultPanel({
    required this.rows,
    required this.myId,
    required this.restartRequested,
    required this.restartTotal,
    required this.onRestart,
    required this.onLeave,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<GameTableColors>()!;
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(color: colors.onTable, fontWeight: FontWeight.w600);
    final someoneLeft = rows.any((r) => r.left);

    return CardContainer(
      color: colors.table,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final row in orderForViewer(rows, myId))
            Container(
              key: rowKey(row.uid),
              width: 360,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: row.rank == 1
                  ? BoxDecoration(
                      border: Border.all(color: colors.currentTurn, width: 2),
                      borderRadius: BorderRadius.circular(8),
                    )
                  : null,
              child: Opacity(
                opacity: row.left ? 0.5 : 1,
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(row.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textStyle),
                    ),
                    if (row.rank == 1)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text('game.win'.tr(), style: textStyle?.copyWith(color: colors.currentTurn)),
                      ),
                    if (row.left)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text('game.left'.tr(), style: textStyle),
                      ),
                    Expanded(
                      child: Wrap(
                        spacing: 2,
                        runSpacing: 2,
                        children: [for (final card in row.cards) SevensCardFace(card: card)],
                      ),
                    ),
                    if (row.number != null) Text(row.number!, style: textStyle),
                  ],
                ),
              ),
            ),
          const SizedBox(height: 12),
          GameTableTheme(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MyButton(onPressed: someoneLeft ? null : onRestart, child: Text('game.restart'.tr())),
                const SizedBox(width: 8),
                Text('$restartRequested/$restartTotal', style: textStyle),
                const SizedBox(width: 24),
                MyButton.secondary(onPressed: onLeave, child: Text('leave'.tr())),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

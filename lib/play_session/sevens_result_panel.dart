import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';

import '../entities/sevens_state.dart';
import '../game_internals/sevens_delegate.dart';
import '../style/app_theme.dart';
import '../style/my_button.dart';
import '../widgets/card_container.dart';
import '../widgets/game_table.dart';
import 'sevens_table_grid.dart';

/// The end of a Sevens game: everyone by rank with their covered cards turned
/// over and their score. See docs/specs/sevens-board.md「結算與慶祝」.
class SevensResultPanel extends StatelessWidget {
  static Key rowKey(String uid) => ValueKey('sevens_result_$uid');

  final SevensState state;
  final SevensDelegate delegate;
  final VoidCallback onRestart;
  final VoidCallback onLeave;

  const SevensResultPanel({
    required this.state,
    required this.delegate,
    required this.onRestart,
    required this.onLeave,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<GameTableColors>()!;
    final textStyle = Theme.of(context).textTheme.bodyLarge?.copyWith(color: colors.onTable, fontWeight: FontWeight.w600);
    final ranking = delegate.ranking(state);
    final humans = state.participants.where((p) => !p.isBot).length;

    return CardContainer(
      color: colors.table,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (i, uid) in ranking.indexed)
            Builder(builder: (context) {
              final player = state.participants.firstWhere((p) => p.uid == uid);
              final isWinner = i == 0;
              return Container(
                key: rowKey(uid),
                width: 360,
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: isWinner
                    ? BoxDecoration(
                        border: Border.all(color: colors.currentTurn, width: 2),
                        borderRadius: BorderRadius.circular(8),
                      )
                    : null,
                child: Row(
                  children: [
                    SizedBox(
                      width: 90,
                      child: Text(player.name, maxLines: 1, overflow: TextOverflow.ellipsis, style: textStyle),
                    ),
                    if (isWinner)
                      Padding(
                        padding: const EdgeInsets.only(right: 4),
                        child: Text('sevens.win'.tr(), style: textStyle?.copyWith(color: colors.currentTurn)),
                      ),
                    Expanded(
                      child: Wrap(
                        spacing: 2,
                        runSpacing: 2,
                        children: [for (final card in player.coveredCards) SevensCardFace(card: card)],
                      ),
                    ),
                    Text('${delegate.scoreOf(player)}', style: textStyle),
                  ],
                ),
              );
            }),
          const SizedBox(height: 12),
          GameTableTheme(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                MyButton(onPressed: onRestart, child: Text('game.restart'.tr())),
                const SizedBox(width: 8),
                Text('${state.restartRequesters.length}/$humans', style: textStyle),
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

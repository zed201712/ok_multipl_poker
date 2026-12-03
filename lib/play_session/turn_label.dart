import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';

/// The label under your own avatar: "your turn", or "next turn" (Poker 99).
/// When neither, it stays invisible but keeps its height.
/// See docs/specs/big-two-board.md and docs/specs/poker-99-board.md.
class TurnLabel extends StatelessWidget {
  final bool isMyTurn;
  final bool isNextTurn;

  const TurnLabel({required this.isMyTurn, this.isNextTurn = false, super.key});

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).extension<GameTableColors>()!;
    final (text, background, foreground) = isMyTurn
        ? ('your_turn', colors.currentTurn, colors.onCurrentTurn)
        : isNextTurn
            ? ('poker_99.next_turn', colors.nextTurn, colors.onNextTurn)
            : ('your_turn', Colors.transparent, Colors.transparent);

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          text.tr(),
          style: TextStyle(fontWeight: FontWeight.bold, color: foreground, fontSize: 16),
        ),
      ),
    );
  }
}

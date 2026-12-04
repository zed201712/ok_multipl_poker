import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/sevens_state.dart';
import '../game_internals/card_suit.dart';
import '../game_internals/playing_card.dart';
import '../style/app_theme.dart';
import '../style/design_system.dart';
import '../style/palette.dart';

/// The four rows of Sevens in the middle of the table, ♠ ♥ ♣ ♦ from top to
/// bottom, A on the left and K on the right. See docs/specs/sevens-board.md
/// 「桌面：四列接龍」.
class SevensTableGrid extends StatefulWidget {
  static const rowSuits = ['S', 'H', 'C', 'D'];
  static const lastPlayedKey = Key('sevens_grid_last_played');
  static const targetKey = Key('sevens_grid_target');

  static Key cellKey(String card) => ValueKey('sevens_cell_$card');
  static Key cardKey(String card) => ValueKey('sevens_card_$card');

  final SevensState state;

  /// The card the player has picked; its cell gets a frame.
  final String? targetCard;

  /// Where a card played by `playerId` flies in from, in this grid's
  /// coordinates.
  final Offset Function(String playerId)? flyFrom;

  const SevensTableGrid({required this.state, this.targetCard, this.flyFrom, super.key});

  @override
  State<SevensTableGrid> createState() => _SevensTableGridState();
}

class _SevensTableGridState extends State<SevensTableGrid> {
  static const _flyDuration = Duration(milliseconds: 300);
  static const _labelWidth = 20.0;

  /// How many cards were on the table when the grid was first shown; the
  /// cards already there do not fly in.
  late final int _firstShownCount = widget.state.tableCards.length;

  @override
  Widget build(BuildContext context) {
    final onTable = Theme.of(context).extension<GameTableColors>()!.onTable;
    final state = widget.state;

    return LayoutBuilder(builder: (context, constraints) {
      final columnWidth = (constraints.maxWidth - _labelWidth) / 13;
      final rowHeight = constraints.maxHeight.isFinite ? constraints.maxHeight / 4 : columnWidth;
      final cellHeight = rowHeight - 2;
      final cellWidth = (cellHeight * 0.75).clamp(0.0, columnWidth - 2);

      Widget cell(String card, int row, int column) {
        final onTableCard = state.tableCards.contains(card);
        final isLast = card == state.lastPlayedCard;
        Widget content = onTableCard
            ? SevensCardFace(card: card, width: cellWidth, height: cellHeight)
            : Container(
                width: cellWidth,
                height: cellHeight,
                decoration: BoxDecoration(
                  border: Border.all(color: onTable.withValues(alpha: 0.25)),
                  borderRadius: BorderRadius.circular(3),
                ),
              );
        if (isLast && onTableCard) {
          final center = Offset(_labelWidth + columnWidth * (column + 0.5), rowHeight * (row + 0.5));
          final from = widget.flyFrom?.call(state.lastPlayedById);
          content = TweenAnimationBuilder<double>(
            key: ValueKey(('flight', state.tableCards.length)),
            tween: Tween(begin: state.tableCards.length <= _firstShownCount || from == null ? 1 : 0, end: 1),
            duration: _flyDuration,
            curve: Curves.easeOut,
            builder: (context, t, child) =>
                Transform.translate(offset: from == null ? Offset.zero : (from - center) * (1 - t), child: child),
            child: _frame(SevensTableGrid.lastPlayedKey, onTable, content),
          );
        }
        if (card == widget.targetCard) {
          content = _frame(SevensTableGrid.targetKey, DesignSystem.tablePrimary, content);
        }
        return SizedBox(
          key: SevensTableGrid.cellKey(card),
          width: columnWidth,
          height: rowHeight,
          child: Center(child: content),
        );
      }

      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final (row, suit) in SevensTableGrid.rowSuits.indexed)
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: _labelWidth,
                  child: Text(
                    PlayingCard.fromString('${suit}1').suit.asCharacter,
                    textAlign: TextAlign.center,
                    style: TextStyle(color: onTable, fontSize: 16),
                  ),
                ),
                for (var rank = 1; rank <= 13; rank++) cell('$suit$rank', row, rank - 1),
              ],
            ),
        ],
      );
    });
  }

  Widget _frame(Key key, Color color, Widget child) => Container(
        key: key,
        decoration: BoxDecoration(
          border: Border.all(color: color, width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: child,
      );
}

/// A small card face: white with the rank and suit at the top left.
class SevensCardFace extends StatelessWidget {
  final String card;
  final double width;
  final double height;

  const SevensCardFace({required this.card, this.width = 22, this.height = 30, super.key});

  static String rankLabel(int rank) => switch (rank) {
        1 => 'A',
        11 => 'J',
        12 => 'Q',
        13 => 'K',
        _ => '$rank',
      };

  @override
  Widget build(BuildContext context) {
    final playing = PlayingCard.fromString(card);
    final palette = context.watch<Palette>();
    final color = playing.suit.color == CardSuitColor.red ? palette.redPen : palette.ink;
    return Container(
      key: SevensTableGrid.cardKey(card),
      width: width,
      height: height,
      padding: const EdgeInsets.only(left: 2, top: 1),
      alignment: Alignment.topLeft,
      decoration: BoxDecoration(color: palette.trueWhite, borderRadius: BorderRadius.circular(3)),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          '${rankLabel(playing.value)}\n${playing.suit.asCharacter}',
          style: TextStyle(color: color, fontSize: 11, height: 1, fontWeight: FontWeight.bold),
        ),
      ),
    );
  }
}

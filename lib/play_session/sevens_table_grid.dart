import 'dart:math';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/sevens_state.dart';
import '../game_internals/card_suit.dart';
import '../game_internals/playing_card.dart';
import '../style/app_theme.dart';
import '../style/design_system.dart';
import '../style/palette.dart';

/// The four rows of Sevens in the middle of the table, ♠ ♥ ♣ ♦ from top to
/// bottom, A on the left and K on the right. Only cards on the table are
/// drawn, overlapping both ways so each card's top-left corner shows. See
/// docs/specs/sevens-board.md「桌面：四列接龍」.
class SevensTableGrid extends StatefulWidget {
  static const rowSuits = ['S', 'H', 'C', 'D'];
  static const lastPlayedKey = Key('sevens_grid_last_played');
  static const targetKey = Key('sevens_grid_target');

  static Key cardKey(String card) => ValueKey('sevens_card_$card');

  final SevensState state;

  /// The card the player has picked; where it would go gets a frame.
  final String? targetCard;

  /// Where a card played by `playerId` flies in from, in this grid's
  /// coordinates.
  final Offset Function(String playerId)? flyFrom;

  const SevensTableGrid({required this.state, this.targetCard, this.flyFrom, super.key});

  static const _widthPerHeight = 0.72;
  static const _rankStep = 0.6; // of a card's width
  static const _rowStep = 0.5; // of a card's height

  /// Where [card] lies when the grid is laid out in [constraints], in the
  /// grid's coordinates; its size is a table card's.
  static Rect slotOf(String card, BoxConstraints constraints) {
    final width = constraints.maxWidth;
    // A whole row, A to K, is one card plus 12 rank steps wide.
    final heightToFitWidth = width / ((1 + 12 * _rankStep) * _widthPerHeight);
    final cardHeight = constraints.maxHeight.isFinite
        ? min(constraints.maxHeight / (1 + 3 * _rowStep), heightToFitWidth)
        : heightToFitWidth;
    final cardWidth = cardHeight * _widthPerHeight;
    final row = rowSuits.indexOf(card[0]);
    final rank = int.parse(card.substring(1));
    return Rect.fromLTWH(
      width / 2 + (rank - 7) * cardWidth * _rankStep - cardWidth / 2,
      row * cardHeight * _rowStep,
      cardWidth,
      cardHeight,
    );
  }

  @override
  State<SevensTableGrid> createState() => _SevensTableGridState();
}

class _SevensTableGridState extends State<SevensTableGrid> {
  static const _flyDuration = Duration(milliseconds: 300);

  /// How many cards were on the table when the grid was first shown; the
  /// cards already there do not fly in.
  late final int _firstShownCount = widget.state.tableCards.length;

  @override
  Widget build(BuildContext context) {
    final onTable = Theme.of(context).extension<GameTableColors>()!.onTable;
    final state = widget.state;

    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final cardSize = SevensTableGrid.slotOf('S7', constraints).size;
      final cardWidth = cardSize.width;
      final cardHeight = cardSize.height;

      Offset topLeftOf(String card) => SevensTableGrid.slotOf(card, constraints).topLeft;

      Widget placed(String card, Widget child) {
        final at = topLeftOf(card);
        return Positioned(left: at.dx, top: at.dy, width: cardWidth, height: cardHeight, child: child);
      }

      Widget face(String card) {
        Widget content = SevensCardFace(card: card, width: cardWidth, height: cardHeight);
        if (card != state.lastPlayedCard) return content;
        final center = topLeftOf(card) + Offset(cardWidth / 2, cardHeight / 2);
        final from = widget.flyFrom?.call(state.lastPlayedById);
        return TweenAnimationBuilder<double>(
          key: ValueKey(('flight', state.tableCards.length)),
          tween: Tween(begin: state.tableCards.length <= _firstShownCount || from == null ? 1 : 0, end: 1),
          duration: _flyDuration,
          curve: Curves.easeOut,
          builder: (context, t, child) =>
              Transform.translate(offset: from == null ? Offset.zero : (from - center) * (1 - t), child: child),
          child: _frame(SevensTableGrid.lastPlayedKey, onTable, content),
        );
      }

      // Paint order: rows top to bottom, low ranks first, so later cards lie on top.
      final cards = [
        for (final suit in SevensTableGrid.rowSuits)
          for (var rank = 1; rank <= 13; rank++)
            if (state.tableCards.contains('$suit$rank')) '$suit$rank',
      ];
      final target = widget.targetCard;

      return SizedBox(
        width: width,
        height: cardHeight * (1 + 3 * SevensTableGrid._rowStep),
        child: Stack(
          children: [
            for (final card in cards) placed(card, face(card)),
            if (target != null) placed(target, _frame(SevensTableGrid.targetKey, DesignSystem.tablePrimary, null)),
          ],
        ),
      );
    });
  }

  /// Drawn over [child], so a framed card keeps its size.
  Widget _frame(Key key, Color color, Widget? child) => Container(
        key: key,
        foregroundDecoration: BoxDecoration(
          border: Border.all(color: color, width: 2),
          borderRadius: BorderRadius.circular(4),
        ),
        child: child,
      );
}

/// A card face on the table: white, rank over suit at the top left and a
/// big suit at the bottom right.
class SevensCardFace extends StatelessWidget {
  final String card;
  final double width;
  final double height;

  const SevensCardFace({required this.card, this.width = 22, this.height = 30, super.key});

  @override
  Widget build(BuildContext context) {
    final playing = PlayingCard.fromString(card);
    final palette = context.watch<Palette>();
    final color = playing.suit.color == CardSuitColor.red ? palette.redPen : palette.ink;
    return Container(
      key: SevensTableGrid.cardKey(card),
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: palette.trueWhite,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: palette.ink.withValues(alpha: 0.2), width: 0.5),
      ),
      child: Stack(
        children: [
          Positioned(
            left: width * 0.08,
            top: height * 0.04,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(playing.rankLabel,
                    style: TextStyle(color: color, fontSize: height * 0.28, height: 1, fontWeight: FontWeight.bold)),
                Text(playing.suit.asCharacter, style: TextStyle(color: color, fontSize: height * 0.24, height: 1)),
              ],
            ),
          ),
          Positioned(
            right: width * 0.08,
            bottom: height * 0.04,
            child: Text(playing.suit.asCharacter, style: TextStyle(color: color, fontSize: height * 0.38, height: 1)),
          ),
        ],
      ),
    );
  }
}

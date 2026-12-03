import 'package:flutter/material.dart';
import 'package:ok_multipl_poker/game_internals/card_player.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:provider/provider.dart';

import '../settings/settings.dart';

/// How far apart the hand's cards are: they overlap to fit [availableWidth],
/// never closer than a 48 tap target, never wider than not overlapping.
/// See docs/specs/big-two-board.md「共用元件」.
double handCardStep({
  required int count,
  required double availableWidth,
  double cardWidth = PlayingCardImageWidget.largeWidth,
}) {
  final widest = cardWidth + 4;
  if (count < 2) return widest;
  return ((availableWidth - cardWidth) / (count - 1)).clamp(48.0, widest);
}

/// A widget that displays a player's hand and allows for card selection.
///
/// It also displays a customizable row of buttons above the hand.
class SelectablePlayerHandWidget extends StatelessWidget {
  static const _selectedLift = 20.0;

  final List<Widget> buttonWidgets;

  const SelectablePlayerHandWidget({
    required this.buttonWidgets,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final player = context.watch<CardPlayer>();
    final settingsController = context.watch<SettingsController>();

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Row of buttons to select the hand type.
        FittedBox(
          fit: BoxFit.scaleDown,
          child:
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: buttonWidgets,
          ),
        ),
        const SizedBox(height: 8),
        // The local player's interactive hand, overlapping.
        LayoutBuilder(
          builder: (context, constraints) {
            return ListenableBuilder(
              listenable: player,
              builder: (context, child) {
                final count = player.hand.length;
                final step = handCardStep(count: count, availableWidth: constraints.maxWidth);
                final handWidth = count == 0 ? 0.0 : PlayingCardImageWidget.largeWidth + step * (count - 1);
                final boxWidth = handWidth.clamp(0.0, constraints.maxWidth);
                final start = (boxWidth - handWidth) / 2;
                return SizedBox(
                  width: boxWidth,
                  height: PlayingCardImageWidget.largeHeight + _selectedLift,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      for (final (i, card) in player.hand.indexed)
                        Positioned(
                          left: start + step * i,
                          top: player.selectedCards.contains(card) ? 0 : _selectedLift,
                          child: GestureDetector(
                            onTap: () {
                              player.toggleCardSelection(card);
                            },
                            child: PlayingCardImageWidget(
                              card,
                              AssetImage(
                                settingsController.currentCardThemeManager.getCardImagePath(card)
                              ),
                              width: PlayingCardImageWidget.largeWidth,
                              height: PlayingCardImageWidget.largeHeight,
                            ),
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ],
    );
  }
}

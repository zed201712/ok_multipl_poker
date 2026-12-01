import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../game_internals/playing_card.dart';
import '../style/design_system.dart';
import '../style/my_button.dart';
import '../style/palette.dart';
import '../widgets/card_container.dart';
import 'show_only_card_area_list.dart';

/// Lists every discarded card of the Big Two table.
class DiscardPileDialog extends StatelessWidget {
  final List<PlayingCard> cards;

  const DiscardPileDialog({super.key, required this.cards});

  @override
  Widget build(BuildContext context) {
    final palette = context.watch<Palette>();
    return Dialog(
      backgroundColor: palette.backgroundSettings,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.all(DesignSystem.m),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: DesignSystem.s),
            SizedBox(
              height: 200,
              child: CardContainer(
                title: 'game.discard_pile'.tr(),
                child: Expanded(
                  child: ShowOnlyCardAreaList(cards: cards),
                ),
              ),
            ),
            const SizedBox(height: DesignSystem.m),
            MyButton.secondary(
              onPressed: () => Navigator.pop(context),
              child: Text('common.close'.tr()),
            ),
          ],
        ),
      ),
    );
  }
}

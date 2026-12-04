import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/sevens_state.dart';
import '../game_internals/playing_card.dart';
import '../game_internals/sevens_delegate.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';
import '../style/my_button.dart';
import '../widgets/game_table.dart';
import 'playing_card_image_widget.dart';
import 'selectable_player_hand_widget.dart';
import 'sevens_table_grid.dart';

/// What sits on the Sevens table: the four rows, the hint banner, the cover
/// button and my hand. Picking a card is local to this widget.
/// See docs/specs/sevens-board.md「自己的區域」.
class SevensPlayArea extends StatefulWidget {
  static Key handCardKey(String card) => ValueKey('sevens_hand_$card');
  static Key dimmedKey(String card) => ValueKey('sevens_dimmed_$card');

  final SevensState state;
  final String myId;
  final void Function(String card) onPlay;
  final void Function(String card) onCover;

  /// Where a card played by `playerId` flies in from, in this area's
  /// coordinates; see [SevensTableGrid.flyFrom].
  final Offset Function(String playerId)? flyFrom;

  const SevensPlayArea({
    required this.state,
    required this.myId,
    required this.onPlay,
    required this.onCover,
    this.flyFrom,
    super.key,
  });

  @override
  State<SevensPlayArea> createState() => _SevensPlayAreaState();
}

class _SevensPlayAreaState extends State<SevensPlayArea> {
  static const _padding = 16.0;
  static const _selectedLift = 20.0;
  static const _dimmedAlpha = 0.45;

  final _delegate = SevensDelegate();
  String? _selected;

  @override
  Widget build(BuildContext context) {
    final settings = context.watch<SettingsController>();
    final tableColors = Theme.of(context).extension<GameTableColors>()!;
    final onTable = tableColors.onTable;
    final tableColor = tableColors.table;
    final state = widget.state;
    final hand = state.participants.firstWhere((p) => p.uid == widget.myId).cards;
    final isMyTurn = state.winner == null && state.currentPlayerId == widget.myId;
    final playable = isMyTurn ? _delegate.playableCards(state, hand) : const <String>[];
    final mustCover = isMyTurn && playable.isEmpty;
    // A pick from an earlier turn no longer counts.
    final selected = isMyTurn && hand.contains(_selected) && (mustCover || playable.contains(_selected))
        ? _selected
        : null;

    void onTap(String card) {
      if (!isMyTurn) return;
      if (mustCover) {
        setState(() => _selected = card);
      } else if (playable.contains(card)) {
        if (card == selected) {
          setState(() => _selected = null);
          widget.onPlay(card);
        } else {
          setState(() => _selected = card);
        }
      }
    }

    bool isDimmed(String card) => isMyTurn && card != selected && (mustCover || !playable.contains(card));

    final hint = Text(
      selected != null && mustCover
          ? '+${SevensDelegate.rankOf(selected)} ${'sevens.points'.tr()}'
          : mustCover
              ? 'sevens.no_playable'.tr()
              : '',
      style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: onTable, fontWeight: FontWeight.bold),
    );

    return Padding(
      padding: const EdgeInsets.all(_padding),
      child: Column(
        children: [
          Expanded(
            child: SevensTableGrid(
              state: state,
              targetCard: mustCover ? null : selected,
              flyFrom: widget.flyFrom == null
                  ? null
                  : (playerId) => widget.flyFrom!(playerId) - const Offset(_padding, _padding),
            ),
          ),
          const SizedBox(height: 4),
          GameTableTheme(
            child: Row(
              children: [
                Expanded(child: hint),
                MyButton(
                  onPressed: mustCover && selected != null ? () => widget.onCover(selected) : null,
                  child: Text('sevens.cover'.tr()),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          LayoutBuilder(builder: (context, constraints) {
            final step = handCardStep(count: hand.length, availableWidth: constraints.maxWidth);
            final handWidth = hand.isEmpty ? 0.0 : PlayingCardImageWidget.largeWidth + step * (hand.length - 1);
            return SizedBox(
              width: handWidth,
              height: PlayingCardImageWidget.largeHeight + _selectedLift,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  for (final (i, card) in hand.indexed)
                    Positioned(
                      left: step * i,
                      top: card == selected ? 0 : _selectedLift,
                      child: GestureDetector(
                        key: SevensPlayArea.handCardKey(card),
                        onTap: () => onTap(card),
                        child: Stack(
                          children: [
                            PlayingCardImageWidget(
                              PlayingCard.fromString(card),
                              AssetImage(settings.currentCardThemeManager.getCardImagePath(PlayingCard.fromString(card))),
                              width: PlayingCardImageWidget.largeWidth,
                              height: PlayingCardImageWidget.largeHeight,
                            ),
                            if (isDimmed(card))
                              Positioned.fill(
                                key: SevensPlayArea.dimmedKey(card),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: tableColor.withValues(alpha: _dimmedAlpha),
                                    borderRadius: const BorderRadius.all(Radius.circular(8)),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            );
          }),
        ],
      ),
    );
  }
}

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/sevens_state.dart';
import '../game_internals/playing_card.dart';
import '../game_internals/sevens_delegate.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';
import '../widgets/game_table.dart';
import 'playing_card_image_widget.dart';
import 'selectable_player_hand_widget.dart';
import 'sevens_table_grid.dart';

/// What sits on the Sevens table: the four rows, the hint banner and my
/// hand. Picking a card, then tapping it again or dragging it onto the rows,
/// plays or covers it; picking is local to this widget.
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

    bool canPick(String card) => isMyTurn && (mustCover || playable.contains(card));

    void confirm(String card) {
      setState(() => _selected = null);
      mustCover ? widget.onCover(card) : widget.onPlay(card);
    }

    void cancel() => setState(() => _selected = null);

    void onTap(String card) {
      if (!canPick(card)) return;
      card == selected ? confirm(card) : setState(() => _selected = card);
    }

    /// [cardCenter] is where the dragged card's center was let go, in the
    /// rows' coordinates; see docs/specs/sevens-board.md「拖曳」.
    void onDrop(String card, Offset cardCenter, BoxConstraints rows) {
      final slot = SevensTableGrid.slotOf(card, rows);
      if (mustCover || (slot.center - cardCenter).distance < slot.width) {
        confirm(card);
      } else {
        cancel();
      }
    }

    bool isDimmed(String card) => isMyTurn && card != selected && (mustCover || !playable.contains(card));

    final hint = Builder(
      builder: (context) => Text(
        selected != null && mustCover
            ? 'sevens.confirm_cover'.tr(args: ['${SevensDelegate.rankOf(selected)}'])
            : mustCover
                ? 'sevens.no_playable'.tr()
                : '',
        style: Theme.of(context).textTheme.bodyLarge?.copyWith(
              color: selected != null && mustCover ? Theme.of(context).colorScheme.error : onTable,
              fontWeight: FontWeight.bold,
            ),
      ),
    );

    return Padding(
      padding: const EdgeInsets.all(_padding),
      child: Column(
        children: [
          Expanded(
            child: LayoutBuilder(
              builder: (context, rows) => DragTarget<String>(
                onAcceptWithDetails: (details) {
                  final box = context.findRenderObject()! as RenderBox;
                  final center = box.globalToLocal(details.offset) +
                      const Offset(PlayingCardImageWidget.largeWidth / 2, PlayingCardImageWidget.largeHeight / 2);
                  onDrop(details.data, center, rows);
                },
                builder: (context, _, _) => GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: cancel,
                  child: SevensTableGrid(
                    state: state,
                    targetCard: mustCover ? null : selected,
                    flyFrom: widget.flyFrom == null
                        ? null
                        : (playerId) => widget.flyFrom!(playerId) - const Offset(_padding, _padding),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 4),
          SizedBox(width: double.infinity, child: GameTableTheme(child: hint)),
          const SizedBox(height: 4),
          LayoutBuilder(builder: (context, constraints) {
            Widget faceOf(String card) => PlayingCardImageWidget(
                  PlayingCard.fromString(card),
                  AssetImage(settings.currentCardThemeManager.getCardImagePath(PlayingCard.fromString(card))),
                  width: PlayingCardImageWidget.largeWidth,
                  height: PlayingCardImageWidget.largeHeight,
                );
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
                            if (canPick(card))
                              Draggable<String>(
                                data: card,
                                feedback: faceOf(card),
                                childWhenDragging: Opacity(opacity: 0.5, child: faceOf(card)),
                                onDragStarted: () => setState(() => _selected = card),
                                onDraggableCanceled: (_, _) => cancel(),
                                child: faceOf(card),
                              )
                            else
                              faceOf(card),
                            if (isDimmed(card))
                              Positioned.fill(
                                key: SevensPlayArea.dimmedKey(card),
                                // The card below still takes the drag.
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: tableColor.withValues(alpha: _dimmedAlpha),
                                      borderRadius: const BorderRadius.all(Radius.circular(8)),
                                    ),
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

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:ok_multipl_poker/play_session/discard_pile_dialog.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:provider/provider.dart';

import '../entities/big_two_state.dart';
import '../game_internals/big_two_card_pattern.dart';
import '../game_internals/playing_card.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';

/// The middle of the table: the last played hand, the animation that brings
/// each new hand in, and the discard pile.
/// See docs/specs/big-two-board.md「桌面出牌區」.
class BigTwoBoardCardArea extends StatefulWidget {
  static const flightKey = Key('last_played_flight');
  static const leavingKey = Key('last_played_leaving');

  /// Where a hand played by `playerId` flies in from, relative to the middle
  /// of this area.
  final Offset Function(String playerId) flyFrom;

  const BigTwoBoardCardArea({required this.flyFrom, super.key});

  @override
  State<BigTwoBoardCardArea> createState() => _BigTwoBoardCardAreaState();
}

class _BigTwoBoardCardAreaState extends State<BigTwoBoardCardArea> {
  static const _flyDuration = Duration(milliseconds: 300);
  static const _leaveDuration = Duration(milliseconds: 200);
  // From the middle of the area towards the discard pile.
  static const _toDiscard = Offset(290, -30);

  List<String>? _shownHand;
  List<String> _leavingHand = const [];
  // Bumped on each new hand; keys the animations so they restart.
  int _handCount = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final hand = Provider.of<BigTwoState>(context).lastPlayedHand;
    if (_shownHand == null) {
      _shownHand = hand;
    } else if (!listEquals(hand, _shownHand)) {
      _leavingHand = _shownHand!;
      _shownHand = hand;
      _handCount++;
    }
  }

  @override
  Widget build(BuildContext context) {
    final bigTwoState = context.watch<BigTwoState>();
    final settingsController = context.watch<SettingsController>();
    final onTable = Theme.of(context).extension<GameTableColors>()!.onTable;

    return Stack(
      alignment: Alignment.topCenter,
      children: [
        if (_leavingHand.isNotEmpty)
          TweenAnimationBuilder<double>(
            key: ValueKey(('leaving', _handCount)),
            tween: Tween(begin: 0, end: 1),
            duration: _leaveDuration,
            onEnd: () => setState(() => _leavingHand = const []),
            builder: (context, t, child) => Transform.translate(
              key: BigTwoBoardCardArea.leavingKey,
              offset: _toDiscard * t,
              child: Transform.scale(
                scale: 1 - 0.7 * t,
                child: Opacity(opacity: 1 - t, child: child),
              ),
            ),
            child: _cards(_leavingHand, settingsController),
          ),

        if (_shownHand!.isNotEmpty)
          // Font line heights vary by device; shrink rather than overflow.
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TweenAnimationBuilder<double>(
                key: ValueKey(('flight', _handCount)),
                // The first hand shown has nothing to fly in from.
                tween: Tween(begin: _handCount == 0 ? 1 : 0, end: 1),
                duration: _flyDuration,
                curve: Curves.easeOut,
                builder: (context, t, child) => Transform.translate(
                  key: BigTwoBoardCardArea.flightKey,
                  offset: widget.flyFrom(bigTwoState.lastPlayedById) * (1 - t),
                  child: child,
                ),
                child: _cards(_shownHand!, settingsController),
              ),
              const SizedBox(height: 8),
              Text(
                _lastPlayedCaption(bigTwoState),
                style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: onTable),
              ),
            ],
            ),
          ),

        if (bigTwoState.uselessCards.isNotEmpty)
          Positioned(
            top: 8,
            right: 24,
            child: InkWell(
              onTap: () {
                showDialog(
                  context: context,
                  builder: (context) {
                    return DiscardPileDialog(cards: bigTwoState.uselessCards.toPlayingCards());
                  },
                );
              },
              child: Column(
                children: [
                  SizedBox(
                    width: PlayingCardImageWidget.smallWidth,
                    height: PlayingCardImageWidget.smallHeight,
                    child: Image.asset(
                      settingsController.currentCardThemeManager.cardBackImagePath,
                      fit: BoxFit.contain,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'game.discard_pile'.tr(),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: onTable),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// 「牌型 · 出牌的人」, or just the player when there is no locked pattern.
  String _lastPlayedCaption(BigTwoState state) {
    final name = state.getParticipantByID(state.lastPlayedById)?.name ?? '';
    if (state.lockedHandType.isEmpty) return name;
    try {
      final pattern = BigTwoCardPattern.fromJson(state.lockedHandType);
      return '${'patterns.${pattern.name}'.tr()} · $name';
    } catch (_) {
      return name;
    }
  }

  Widget _cards(List<String> hand, SettingsController settingsController) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        for (final card in hand.map(PlayingCard.fromString))
          PlayingCardImageWidget(
            card,
            AssetImage(settingsController.currentCardThemeManager.getCardImagePath(card)),
          ),
      ],
    );
  }
}

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/widgets/card_container.dart';
import 'package:ok_multipl_poker/widgets/player_avatar_widget.dart';

import '../entities/big_two_player.dart';
import '../entities/blackjack_player.dart';
import '../game_internals/blackjack_delegate.dart';
import '../entities/sevens_player.dart';

/// An opponent's seat around the table: avatar, name, cards left, and whose
/// turn it is. See docs/specs/big-two-board.md「對手座位」 and
/// docs/specs/sevens-board.md「對手座位」 and docs/specs/blackjack-board.md「對手座位」.
class OpponentSeat extends StatelessWidget {
  static const turnRingKey = Key('opponent_seat_turn_ring');

  final String name;
  final int avatarNumber;
  final int cardCount;

  /// Sevens only: how many cards this player has covered.
  final int? coveredCount;

  /// Translation key of the top line when it is not this player's turn
  /// (passed, covered), or null for none.
  final String? idleStatus;

  /// Translation key of the top line on this player's turn.
  final String turnStatus;

  /// Blackjack only: the hand's points and the total score.
  final int? points;
  final int? score;

  final bool isCurrentTurn;

  /// Side seats stack top to bottom; the top seat puts the text beside the
  /// avatar so it stays short.
  final Axis direction;

  OpponentSeat({
    required BigTwoPlayer player,
    required this.isCurrentTurn,
    this.direction = Axis.vertical,
    super.key,
  })  : name = player.name,
        avatarNumber = player.avatarNumber,
        cardCount = player.cards.length,
        coveredCount = null,
        idleStatus = player.hasPassed ? 'pass' : null,
        turnStatus = 'game.playing_now',
        points = null,
        score = null;

  OpponentSeat.sevens({
    required SevensPlayer player,
    required this.isCurrentTurn,
    this.direction = Axis.vertical,
    super.key,
  })  : name = player.name,
        avatarNumber = player.avatarNumber,
        cardCount = player.cards.length,
        coveredCount = player.coveredCards.length,
        idleStatus = player.lastActionWasCover ? 'sevens.covered' : null,
        turnStatus = 'game.playing_now',
        points = null,
        score = null;

  /// Everyone decides at once: a player still deciding this step counts as
  /// on turn ("thinking"); see docs/specs/blackjack-board.md「對手座位」.
  OpponentSeat.blackjack({
    required BlackjackPlayer player,
    this.direction = Axis.vertical,
    super.key,
  })  : name = player.name,
        avatarNumber = player.avatarNumber,
        cardCount = player.cards.length,
        coveredCount = null,
        isCurrentTurn = !player.stood && player.decision.isEmpty,
        turnStatus = 'blackjack.status_thinking',
        idleStatus = !player.stood
            ? 'blackjack.status_decided'
            : BlackjackDelegate.isBust(player.cards)
                ? 'blackjack.status_bust'
                : BlackjackDelegate.pointsOf(player.cards) == 21
                    ? 'blackjack.status_21'
                    : 'blackjack.status_stand',
        points = BlackjackDelegate.pointsOf(player.cards),
        score = player.score;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    final colors = theme.extension<GameTableColors>()!;

    final Color nameColor = isCurrentTurn ? colors.currentTurn : colors.onTable;

    final avatar = PlayerAvatarWidget(avatarNumber: avatarNumber, size: 40);

    // The top line: whose turn it is wins over having passed or covered.
    final Widget? status = isCurrentTurn
        ? Text(
            turnStatus.tr(),
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.currentTurn,
              fontWeight: FontWeight.bold,
            ),
          )
        : idleStatus != null
            ? Text(
                idleStatus!.tr(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onTable,
                  fontWeight: FontWeight.bold,
                ),
              )
            : null;
    final ringedAvatar = isCurrentTurn
        ? Container(
            key: turnRingKey,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: colors.currentTurn, width: 4),
            ),
            child: avatar,
          )
        : Padding(padding: const EdgeInsets.all(4), child: avatar);
    final nameText = Text(
      name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.bodyLarge?.copyWith(
        color: nameColor,
        fontWeight: FontWeight.w600,
        letterSpacing: 0.3,
      ),
    );
    final countStyle = TextStyle(
      fontSize: 22,
      fontWeight: FontWeight.bold,
      color: colors.onTable,
    );
    final count = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.style, color: colors.onTable, size: 22),
        const SizedBox(width: 4),
        Text('$cardCount', style: countStyle),
        if (coveredCount != null) ...[
          const SizedBox(width: 8),
          Icon(Icons.flip_to_back, color: colors.onTable, size: 22),
          const SizedBox(width: 4),
          Text('$coveredCount', style: countStyle),
        ],
        if (points != null) ...[
          const SizedBox(width: 8),
          Text('$points', style: countStyle),
        ],
        if (score != null) ...[
          const SizedBox(width: 8),
          Icon(Icons.star, color: colors.onTable, size: 22),
          const SizedBox(width: 4),
          Text('$score', style: countStyle),
        ],
      ],
    );

    return FittedBox(
      fit: BoxFit.scaleDown,
      child: CardContainer(
        color: colors.table,
        child: direction == Axis.vertical
            ? Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status != null) status,
                  ringedAvatar,
                  const SizedBox(height: 4),
                  nameText,
                  count,
                ],
              )
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ringedAvatar,
                  const SizedBox(width: 8),
                  Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (status != null) status,
                      nameText,
                      count,
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

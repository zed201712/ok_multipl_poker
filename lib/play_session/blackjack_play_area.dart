import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../entities/blackjack_state.dart';
import '../game_internals/blackjack_delegate.dart';
import '../game_internals/playing_card.dart';
import '../settings/settings.dart';
import '../style/app_theme.dart';
import '../style/my_button.dart';
import '../widgets/game_table.dart';
import 'playing_card_image_widget.dart';

/// 一手牌的點數文字：軟牌寫「小 / 大」，爆牌寫「爆 N」，其他只寫點數。
/// 見 docs/specs/blackjack-board.md「自己的區域」。
String blackjackPointsText(List<String> cards) {
  final points = BlackjackDelegate.pointsOf(cards);
  if (points > 21) return 'blackjack.bust_points'.tr(args: ['$points']);
  if (BlackjackDelegate.isSoft(cards) && points < 21) return '${points - 10} / $points';
  return '$points';
}

/// What sits on the Blackjack table: the round and the deck at the top, the
/// hint banner, my hand with its points and the hit / stand buttons.
/// See docs/specs/blackjack-board.md.
class BlackjackPlayArea extends StatefulWidget {
  static const hitKey = Key('blackjack_hit');
  static const standKey = Key('blackjack_stand');
  static const roundKey = Key('blackjack_round');
  static const myPointsKey = Key('blackjack_my_points');
  static const deckKey = Key('blackjack_deck');

  static Key cardKey(String card) => ValueKey('blackjack_card_$card');

  static const _padding = 16.0;
  static const _buttonsWidth = 200.0;
  static const _buttonsHeight = 48.0;
  static const _pointsWidth = 88.0;

  final BlackjackState state;
  final String myId;

  /// 回傳有沒有送出；送出後按鈕鎖住，見 docs/specs/blackjack-board.md「自己的區域」。
  final Future<bool> Function() onHit;
  final Future<bool> Function() onStand;

  const BlackjackPlayArea({
    required this.state,
    required this.myId,
    required this.onHit,
    required this.onStand,
    super.key,
  });

  @override
  State<BlackjackPlayArea> createState() => _BlackjackPlayAreaState();
}

class _BlackjackPlayAreaState extends State<BlackjackPlayArea> {
  bool _locked = false;

  static String _mine(BlackjackState state, String myId) {
    final me = state.player(myId);
    return '${state.round}|${me.cards}|${me.stood}|${me.decision}';
  }

  @override
  void didUpdateWidget(BlackjackPlayArea oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_mine(oldWidget.state, oldWidget.myId) != _mine(widget.state, widget.myId)) _locked = false;
  }

  Future<void> _send(Future<bool> Function() send) async {
    if (_locked) return;
    _locked = true;
    final sent = await send();
    if (!sent && mounted) _locked = false;
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final settings = context.watch<SettingsController>();
    final theme = Theme.of(context);
    final onTable = theme.extension<GameTableColors>()!.onTable;
    final me = state.player(widget.myId);
    final deciding = state.winner == null && !me.stood && me.decision.isEmpty;
    final bust = BlackjackDelegate.isBust(me.cards);
    final textStyle = theme.textTheme.bodyLarge?.copyWith(color: onTable, fontWeight: FontWeight.bold);

    return GameTableTheme(
      child: Padding(
        padding: const EdgeInsets.all(BlackjackPlayArea._padding),
        child: Column(
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'blackjack.round'.tr(args: ['${state.round}', '${BlackjackDelegate.rounds}']),
                  key: BlackjackPlayArea.roundKey,
                  style: textStyle,
                ),
                const SizedBox(width: 12),
                Image.asset(
                  settings.currentCardThemeManager.cardBackImagePath,
                  key: BlackjackPlayArea.deckKey,
                  width: 30,
                  height: 44,
                ),
              ],
            ),
            const Spacer(),
            Text(
              deciding ? 'blackjack.hint_decide'.tr() : (state.winner == null ? 'blackjack.hint_waiting'.tr() : ''),
              style: textStyle,
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                SizedBox(
                  width: BlackjackPlayArea._pointsWidth,
                  child: Text(
                    blackjackPointsText(me.cards),
                    key: BlackjackPlayArea.myPointsKey,
                    style: textStyle?.copyWith(fontSize: 22, color: bust ? theme.colorScheme.error : onTable),
                  ),
                ),
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        for (final card in me.cards)
                          Padding(
                            key: BlackjackPlayArea.cardKey(card),
                            padding: const EdgeInsets.symmetric(horizontal: 2),
                            child: PlayingCardImageWidget(
                              PlayingCard.fromString(card),
                              AssetImage(
                                  settings.currentCardThemeManager.getCardImagePath(PlayingCard.fromString(card))),
                              width: PlayingCardImageWidget.largeWidth,
                              height: PlayingCardImageWidget.largeHeight,
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                SizedBox(
                  width: BlackjackPlayArea._buttonsWidth,
                  height: BlackjackPlayArea._buttonsHeight,
                  child: deciding
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: Row(
                            children: [
                              MyButton(
                                key: BlackjackPlayArea.hitKey,
                                onPressed: () => _send(widget.onHit),
                                child: Text('blackjack.hit'.tr()),
                              ),
                              const SizedBox(width: 8),
                              MyButton.secondary(
                                key: BlackjackPlayArea.standKey,
                                onPressed: () => _send(widget.onStand),
                                child: Text('blackjack.stand'.tr()),
                              ),
                            ],
                          ),
                        )
                      : null,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

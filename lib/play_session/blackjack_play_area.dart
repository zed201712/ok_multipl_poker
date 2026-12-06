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

/// 剛結束那一回合的結果卡片：每人的牌、點數、有沒有 +1，每排 3 張。
/// 見 docs/specs/blackjack-board.md「回合結果（停住）」。
class BlackjackRoundResult extends StatelessWidget {
  static Key rowKey(String uid) => ValueKey('blackjack_round_$uid');

  static const _cardWidth = 24.0;
  static const _entryWidth = 200.0;
  static const _spacing = 8.0;

  final BlackjackState state;

  const BlackjackRoundResult({required this.state, super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.extension<GameTableColors>()!;
    final textStyle = theme.textTheme.bodyMedium?.copyWith(color: colors.onTable, fontWeight: FontWeight.w600);
    final settings = context.watch<SettingsController>();

    return SizedBox(
      width: _entryWidth * 3 + _spacing * 2,
      child: Wrap(
        alignment: WrapAlignment.center,
        spacing: _spacing,
        runSpacing: 4,
        children: [
          for (final r in state.lastRound)
            Container(
              key: rowKey(r.uid),
              width: _entryWidth,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                border: Border.all(color: r.scored ? colors.currentTurn : Colors.transparent, width: 2),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(state.player(r.uid).name, style: textStyle, overflow: TextOverflow.ellipsis),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          blackjackPointsText(r.cards),
                          overflow: TextOverflow.ellipsis,
                          style: textStyle?.copyWith(
                            color: BlackjackDelegate.isBust(r.cards) ? theme.colorScheme.error : null,
                          ),
                        ),
                      ),
                      if (r.scored) ...[
                        const SizedBox(width: 4),
                        Text('+1', style: textStyle?.copyWith(color: colors.currentTurn)),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Row(
                    children: [
                      for (final card in r.cards)
                        Padding(
                          padding: const EdgeInsets.only(right: 2),
                          child: PlayingCardImageWidget(
                            PlayingCard.fromString(card),
                            AssetImage(settings.currentCardThemeManager.getCardImagePath(PlayingCard.fromString(card))),
                            width: _cardWidth,
                            height:
                                _cardWidth * PlayingCardImageWidget.defaultHeight / PlayingCardImageWidget.defaultWidth,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// What sits on the Blackjack table: the round and the deck at the top, the
/// hint banner, my hand with its points and the hit / stand buttons; while a
/// round's result is held, its title, result cards and the continue button
/// take the place of the round, the empty middle and the buttons.
/// See docs/specs/blackjack-board.md.
class BlackjackPlayArea extends StatefulWidget {
  static const hitKey = Key('blackjack_hit');
  static const standKey = Key('blackjack_stand');
  static const roundKey = Key('blackjack_round');
  static const myPointsKey = Key('blackjack_my_points');
  static const deckKey = Key('blackjack_deck');
  static const continueKey = Key('blackjack_continue');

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

  /// 不是 null 時畫面停在 [state] 剛結束那回合的結果，見 docs/specs/blackjack-board.md「回合結果（停住）」。
  final VoidCallback? onContinue;

  const BlackjackPlayArea({
    required this.state,
    required this.myId,
    required this.onHit,
    required this.onStand,
    this.onContinue,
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
    final onContinue = widget.onContinue;
    final state = widget.state;
    final settings = context.watch<SettingsController>();
    final theme = Theme.of(context);
    final onTable = theme.extension<GameTableColors>()!.onTable;
    final me = state.player(widget.myId);
    final deciding = onContinue == null && state.winner == null && !me.stood && me.decision.isEmpty;
    final bust = BlackjackDelegate.isBust(me.cards);
    final textStyle = theme.textTheme.bodyLarge?.copyWith(color: onTable, fontWeight: FontWeight.bold);
    final hint = switch (()) {
      _ when deciding => 'blackjack.hint_decide'.tr(),
      _ when !me.stood => 'blackjack.hint_waiting'.tr(),
      _ when bust => 'blackjack.hint_you_bust'.tr(),
      _ when BlackjackDelegate.pointsOf(me.cards) == 21 => 'blackjack.hint_you_21'.tr(),
      _ => 'blackjack.hint_you_stand'.tr(),
    };

    return GameTableTheme(
      child: Padding(
        padding: const EdgeInsets.all(BlackjackPlayArea._padding),
        child: Column(
          children: [
            SizedBox(
              height: 48,
              child: Center(
                child: onContinue != null
                    ? FittedBox(fit: BoxFit.scaleDown, child: _heldTitle(textStyle))
                    : Row(
                        mainAxisSize: MainAxisSize.min,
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
              ),
            ),
            // 放不下時縮小結果卡片，不擠到手牌。
            Expanded(
              child: onContinue != null
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: BlackjackRoundResult(state: state),
                    )
                  : const SizedBox.shrink(),
            ),
            Text(hint, style: textStyle),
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
                      : onContinue != null
                      ? FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerRight,
                          child: MyButton(
                            key: BlackjackPlayArea.continueKey,
                            onPressed: onContinue,
                            child: Text(
                              state.winner == null ? 'blackjack.continue'.tr() : 'blackjack.see_results'.tr(),
                            ),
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

  /// 停住時回合數那一排：「第 N 回合結果」，所有人都爆牌時接「沒有人得分」。
  Widget _heldTitle(TextStyle? textStyle) {
    final state = widget.state;
    // 第 5 回合結束時不再發牌，round 就是剛結束的回合。
    final endedRound = state.winner == null ? state.round - 1 : state.round;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('blackjack.round_result'.tr(args: ['$endedRound']), style: textStyle),
        if (state.lastRound.every((r) => !r.scored)) ...[
          const SizedBox(width: 8),
          Text('blackjack.no_one_scored'.tr(), style: textStyle),
        ],
      ],
    );
  }
}

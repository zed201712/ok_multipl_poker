import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/game_internals/card_player.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:ok_multipl_poker/play_session/selectable_player_hand_widget.dart';
import 'package:provider/provider.dart';

import 'table_test_harness.dart';

/// 牌面文字在左上角，手牌重疊時也不被下一張蓋住
/// （docs/specs/big-two-board.md「共用元件」PlayingCardImageWidget、SelectablePlayerHandWidget）。
void main() {
  testWidgets('點數在上、花色在下，字高為牌寬的 0.26 與 0.22', (tester) async {
    final player = CardPlayer(initialHand: [PlayingCard.fromString('C10')]);
    await pumpTable(
      tester,
      Center(
        child: SizedBox(
          width: 656,
          child: ChangeNotifierProvider.value(
            value: player,
            child: const SelectablePlayerHandWidget(buttonWidgets: [SizedBox(height: 48)]),
          ),
        ),
      ),
    );
    final rank = find.text('10');
    final suit = find.text('♣');
    expect(tester.getRect(rank).bottom, lessThanOrEqualTo(tester.getRect(suit).top + 0.01), reason: '花色在點數正下方');
    expect(tester.widget<Text>(rank).style?.fontSize, closeTo(PlayingCardImageWidget.largeWidth * 0.26, 0.01));
    expect(tester.widget<Text>(rank).style?.fontWeight, FontWeight.bold);
    expect(tester.widget<Text>(suit).style?.fontSize, closeTo(PlayingCardImageWidget.largeWidth * 0.22, 0.01));
  });

  testWidgets('13 張擠在 656 寬（每張露出 48）時，每張牌的文字都完整露出', (tester) async {
    const codes = ['D3', 'S3', 'C10', 'H10', 'D10', 'S10', 'H12', 'C12', 'D12', 'S13', 'D2', 'H2', 'S2'];
    final player = CardPlayer(initialHand: codes.map(PlayingCard.fromString).toList());
    await pumpTable(
      tester,
      Center(
        child: SizedBox(
          width: 656,
          child: ChangeNotifierProvider.value(
            value: player,
            child: const SelectablePlayerHandWidget(buttonWidgets: [SizedBox(height: 48)]),
          ),
        ),
      ),
    );
    final cards = find.byType(PlayingCardImageWidget);
    for (var i = 0; i < codes.length - 1; i++) {
      final labels = find.descendant(of: cards.at(i), matching: find.byType(Text));
      final nextLeft = tester.getRect(cards.at(i + 1)).left;
      expect(labels, findsNWidgets(2), reason: '點數與花色各一行');
      for (final label in labels.evaluate()) {
        expect(tester.getRect(find.byWidget(label.widget)).right, lessThanOrEqualTo(nextLeft),
            reason: '第 ${i + 1} 張的文字被下一張蓋住');
      }
    }
  });
}

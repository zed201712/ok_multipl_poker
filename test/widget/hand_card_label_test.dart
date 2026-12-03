import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/game_internals/card_player.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:ok_multipl_poker/play_session/selectable_player_hand_widget.dart';
import 'package:provider/provider.dart';

import 'table_test_harness.dart';

/// 牌面文字在左上角，手牌重疊到下限 48 時也不被下一張蓋住
/// （docs/specs/big-two-board.md「共用元件」PlayingCardImageWidget、SelectablePlayerHandWidget）。
void main() {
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
      final label = find.descendant(of: cards.at(i), matching: find.byType(Text));
      final nextLeft = tester.getRect(cards.at(i + 1)).left;
      expect(tester.getRect(label).right, lessThanOrEqualTo(nextLeft), reason: '第 ${i + 1} 張的文字被下一張蓋住');
    }
  });
}

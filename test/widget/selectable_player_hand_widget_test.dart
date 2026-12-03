import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/game_internals/card_player.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:ok_multipl_poker/play_session/selectable_player_hand_widget.dart';
import 'package:provider/provider.dart';

import 'table_test_harness.dart';

/// 手牌重疊排列與選取（docs/specs/big-two-board.md「共用元件」SelectablePlayerHandWidget）。
void main() {
  const codes = ['D3', 'S3', 'C5', 'H5', 'D9', 'H9', 'H10', 'C12', 'D12', 'S13', 'D2', 'H2', 'S2'];

  Future<CardPlayer> pumpHand(WidgetTester tester, {double width = 704, List<String> hand = codes}) async {
    final player = CardPlayer(initialHand: hand.map(PlayingCard.fromString).toList());
    await pumpTable(tester, 
      Center(
        child: SizedBox(
          width: width,
          child: ChangeNotifierProvider.value(
            value: player,
            child: const SelectablePlayerHandWidget(buttonWidgets: [SizedBox(height: 48)]),
          ),
        ),
      ),
    );
    return player;
  }

  Rect cardRect(WidgetTester tester, int i) =>
      tester.getRect(find.byType(PlayingCardImageWidget).at(i));

  testWidgets('手牌用 large 尺寸（80 寬）', (tester) async {
    await pumpHand(tester);
    expect(cardRect(tester, 0).width, PlayingCardImageWidget.largeWidth);
    expect(PlayingCardImageWidget.largeWidth, 80);
  });

  testWidgets('13 張在 704 寬裡重疊排列，每張露出 52', (tester) async {
    await pumpHand(tester);
    for (var i = 1; i < codes.length; i++) {
      expect(cardRect(tester, i).left - cardRect(tester, i - 1).left, closeTo(52, 0.01));
    }
  });

  testWidgets('18 張（3 人局起始玩家）在 656 寬裡：整手牌不超出可用寬', (tester) async {
    const eighteen = [...codes, 'C3', 'H3', 'C4', 'D4', 'H4'];
    await pumpHand(tester, width: 656, hand: eighteen);
    final area = tester.getRect(find.byType(SelectablePlayerHandWidget));
    expect(cardRect(tester, 0).left, greaterThanOrEqualTo(area.left - 0.01));
    expect(cardRect(tester, eighteen.length - 1).right, lessThanOrEqualTo(area.right + 0.01));
  });

  testWidgets('選取的牌上移 20', (tester) async {
    final player = await pumpHand(tester);
    player.toggleCardSelection(player.hand[4]);
    await tester.pump();
    expect(cardRect(tester, 3).top - cardRect(tester, 4).top, closeTo(20, 0.01));
  });

  testWidgets('點一張牌露出的部分，選到的是那一張（不是蓋在上面的下一張）', (tester) async {
    final player = await pumpHand(tester);
    final r = cardRect(tester, 2);
    await tester.tapAt(Offset(r.left + 20, r.center.dy));
    await tester.pump();
    expect(player.selectedCards, [player.hand[2]]);
  });
}

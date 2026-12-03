import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/play_session/selectable_player_hand_widget.dart';

/// 手牌每張露出的寬（docs/specs/big-two-board.md「共用元件」SelectablePlayerHandWidget）。
void main() {
  const cardWidth = 80.0;

  test('13 張放進 704 寬：每張露出 52', () {
    expect(handCardStep(count: 13, availableWidth: 704, cardWidth: cardWidth), 52);
  });

  test('張數少時不重疊：上限是牌寬 + 4', () {
    expect(handCardStep(count: 5, availableWidth: 704, cardWidth: cardWidth), cardWidth + 4);
  });

  test('最多 18 張放進 656 寬：整手牌不超出可用寬', () {
    final step = handCardStep(count: 18, availableWidth: 656, cardWidth: cardWidth);
    expect(cardWidth + step * 17, closeTo(656, 0.01));
  });

  test('18 張時每張露出的寬仍大於左上角最寬的文字「♣10」（約 31）', () {
    expect(handCardStep(count: 18, availableWidth: 656, cardWidth: cardWidth), greaterThan(31));
  });

  test('0 張、1 張不會除以零', () {
    expect(handCardStep(count: 0, availableWidth: 704, cardWidth: cardWidth), cardWidth + 4);
    expect(handCardStep(count: 1, availableWidth: 704, cardWidth: cardWidth), cardWidth + 4);
  });
}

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

  test('張數多到放不下時，露出的寬不低於 48（點擊範圍，原則 3）', () {
    expect(handCardStep(count: 18, availableWidth: 704, cardWidth: cardWidth), 48);
  });

  test('0 張、1 張不會除以零', () {
    expect(handCardStep(count: 0, availableWidth: 704, cardWidth: cardWidth), cardWidth + 4);
    expect(handCardStep(count: 1, availableWidth: 704, cardWidth: cardWidth), cardWidth + 4);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/design_system.dart';
import 'package:ok_multipl_poker/style/palette.dart';

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance(), lb = b.computeLuminance();
  final hi = la > lb ? la : lb, lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

/// 牌桌色（docs/specs/design-system.md「牌桌」）。
void main() {
  final theme = buildAppTheme(Palette());

  test('牌桌色的值', () {
    expect(DesignSystem.table, const Color(0xff24324a));
  });

  test('牌桌上的文字是白色', () {
    expect(DesignSystem.onTable, const Color(0xffffffff));
  });

  test('牌桌色帶種子色的色相（藍），彩度低（原則 2）', () {
    final hsl = HSLColor.fromColor(DesignSystem.table);
    final seedHue = HSLColor.fromColor(DesignSystem.seed).hue;
    expect((hsl.hue - seedHue).abs(), lessThan(10));
    expect(hsl.saturation, lessThan(0.4));
  });

  test('theme 帶 GameTableColors，值等於 DesignSystem', () {
    expect(theme.extension<GameTableColors>()!.table, DesignSystem.table);
    expect(theme.extension<GameTableColors>()!.onTable, DesignSystem.onTable);
  });

  test('牌桌上的一般文字至少 7:1（原則 3）', () {
    expect(contrast(DesignSystem.onTable, DesignSystem.table), greaterThanOrEqualTo(7));
  });

  test('白色牌面與牌桌至少 3:1（非文字元件，原則 3）', () {
    expect(contrast(Colors.white, DesignSystem.table), greaterThanOrEqualTo(3));
  });
}

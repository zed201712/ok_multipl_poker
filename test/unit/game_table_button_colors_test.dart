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

/// Material 3 disabled text: onSurface at 38%, painted on the table.
Color disabledText(Color onSurface) => Color.alphaBlend(onSurface.withValues(alpha: 0.38), DesignSystem.table);

/// 牌桌上的按鈕配色（docs/specs/design-system.md「牌桌」）。
void main() {
  final appTheme = buildAppTheme(Palette());
  final tableScheme = buildTableTheme(appTheme).colorScheme;

  test('釘住的值（種子色的深色配色）', () {
    expect(DesignSystem.tablePrimary, const Color(0xffb0c6ff));
    expect(DesignSystem.tableOnPrimary, const Color(0xff152e60));
    expect(DesignSystem.tableOnSurface, const Color(0xffe2e2e9));
  });

  test('buildTableTheme 套用釘住的值', () {
    expect(tableScheme.primary, DesignSystem.tablePrimary);
    expect(tableScheme.onPrimary, DesignSystem.tableOnPrimary);
    expect(tableScheme.onSurface, DesignSystem.tableOnSurface);
  });

  test('buildTableTheme 只換配色，字級沿用 app theme', () {
    expect(buildTableTheme(appTheme).textTheme.labelLarge!.fontSize, appTheme.textTheme.labelLarge!.fontSize);
  });

  test('app 的主色放在牌桌上不到 3:1（所以牌桌上的按鈕要換配色）', () {
    expect(contrast(appTheme.colorScheme.primary, DesignSystem.table), lessThan(3));
  });

  test('app 的停用色放在牌桌上幾乎看不見（< 1.5:1）', () {
    expect(contrast(disabledText(appTheme.colorScheme.onSurface), DesignSystem.table), lessThan(1.5));
  });

  test('牌桌上的主要按鈕：底色與牌桌至少 3:1，字與底色至少 4.5:1', () {
    expect(contrast(tableScheme.primary, DesignSystem.table), greaterThanOrEqualTo(3));
    expect(contrast(tableScheme.onPrimary, tableScheme.primary), greaterThanOrEqualTo(4.5));
  });

  test('牌桌上的停用按鈕：字與牌桌至少 2.5:1，看得出按鈕在那裡', () {
    expect(contrast(disabledText(tableScheme.onSurface), DesignSystem.table), greaterThanOrEqualTo(2.5));
  });
}

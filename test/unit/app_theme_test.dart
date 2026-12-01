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

void main() {
  final palette = Palette();
  final theme = buildAppTheme(palette);
  final scheme = theme.colorScheme;

  group('DesignSystem 的值就是這次的決定', () {
    test('種子色不變', () {
      expect(DesignSystem.seed, const Color(0xff0050bc));
    });

    test('主要按鈕的顏色和改版前相同', () {
      expect(DesignSystem.primary, const Color(0xff475d92));
      expect(DesignSystem.onPrimary, const Color(0xffffffff));
    });

    test('次要按鈕用 C 色調（淺藍底 + 深藍字）', () {
      expect(DesignSystem.primaryContainer, const Color(0xffd9e2ff));
      expect(DesignSystem.onPrimaryContainer, const Color(0xff001945));
    });

    test('字級 5 級：display 48、title 32 用 Permanent Marker', () {
      expect(DesignSystem.display.fontSize, 48);
      expect(DesignSystem.display.fontFamily, 'Permanent Marker');
      expect(DesignSystem.title.fontSize, 32);
      expect(DesignSystem.title.fontFamily, 'Permanent Marker');
    });

    test('button 20 粗體，達到大字門檻（粗體 ≥ 18.5）', () {
      expect(DesignSystem.button.fontSize, 20);
      expect(DesignSystem.button.fontWeight, FontWeight.w700);
    });

    test('body 16、caption 12', () {
      expect(DesignSystem.body.fontSize, 16);
      expect(DesignSystem.caption.fontSize, 12);
    });

    test('間距刻度是 4、8、16、24、32、48、64，每個都是 4 的倍數（原則 4）', () {
      const all = [DesignSystem.xs, DesignSystem.s, DesignSystem.m, DesignSystem.l, DesignSystem.xl, DesignSystem.xxl, DesignSystem.xxxl];
      expect(all, [4.0, 8.0, 16.0, 24.0, 32.0, 48.0, 64.0]);
      for (final v in all) {
        expect(v % 4, 0, reason: '$v 不是 4 的倍數');
      }
    });
  });

  group('buildAppTheme 套用 DesignSystem', () {
    test('釘住的顏色', () {
      expect(scheme.primary, DesignSystem.primary);
      expect(scheme.onPrimary, DesignSystem.onPrimary);
      expect(scheme.primaryContainer, DesignSystem.primaryContainer);
      expect(scheme.onPrimaryContainer, DesignSystem.onPrimaryContainer);
    });

    test('中性色由種子色產生（帶藍）', () {
      expect(scheme.onSurface, const Color(0xff1a1b20));
      expect(scheme.onSurfaceVariant, const Color(0xff44464f));
      expect(scheme.surfaceContainerHighest, const Color(0xffe2e2e9));
    });

    test('字級對應到 TextTheme', () {
      final t = theme.textTheme;
      expect(t.displaySmall!.fontSize, DesignSystem.display.fontSize);
      expect(t.displaySmall!.fontFamily, DesignSystem.display.fontFamily);
      expect(t.headlineSmall!.fontSize, DesignSystem.title.fontSize);
      expect(t.headlineSmall!.fontFamily, DesignSystem.title.fontFamily);
      expect(t.labelLarge!.fontSize, DesignSystem.button.fontSize);
      expect(t.labelLarge!.fontWeight, DesignSystem.button.fontWeight);
      expect(t.bodyLarge!.fontSize, DesignSystem.body.fontSize);
      expect(t.bodySmall!.fontSize, DesignSystem.caption.fontSize);
    });
  });

  group('對比度（docs/UI設計原則.md 原則 3）', () {
    test('按鈕文字是大字，至少 4.5:1', () {
      expect(contrast(scheme.onPrimary, scheme.primary), greaterThanOrEqualTo(4.5));
      expect(contrast(scheme.onPrimaryContainer, scheme.primaryContainer), greaterThanOrEqualTo(4.5));
    });

    test('sheet 與 dialog 背景上的一般文字至少 7:1', () {
      expect(contrast(palette.ink, palette.backgroundSettings), greaterThanOrEqualTo(7));
      expect(contrast(scheme.onSurface, palette.backgroundSettings), greaterThanOrEqualTo(7));
    });

    test('標題標籤文字至少 7:1', () {
      expect(contrast(scheme.onSurface, scheme.surfaceContainerHighest), greaterThanOrEqualTo(7));
    });

    test('輸入框框線（非文字元件）至少 3:1', () {
      expect(contrast(scheme.onSurfaceVariant, palette.backgroundSettings), greaterThanOrEqualTo(3));
    });

    test('深藍字放在 sheet 背景上不合格（所以次要按鈕要有實心底）', () {
      expect(contrast(scheme.primary, palette.backgroundSettings), lessThan(4.5));
    });
  });
}

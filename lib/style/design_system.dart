import 'package:flutter/material.dart';

/// The decided values of the design system. See docs/specs/design-system.md.
///
/// Only [buildAppTheme] reads the colors and text styles; widgets get them
/// from `Theme.of(context)`. Spacing is the exception: use these constants
/// directly.
abstract final class DesignSystem {
  // Colors. The scheme is generated from [seed]; the decided roles are pinned
  // so a Flutter upgrade that changes the generator does not change them.
  static const seed = Color(0xff0050bc);
  static const primary = Color(0xff475d92);
  static const onPrimary = Color(0xffffffff);
  static const primaryContainer = Color(0xffd9e2ff);
  static const onPrimaryContainer = Color(0xff001945);
  // The game table under the cards: the seed's hue, low saturation.
  static const table = Color(0xff24324a);
  static const onTable = Color(0xffffffff);
  // Buttons on the table: the seed's dark scheme, since the table is dark.
  static const tablePrimary = Color(0xffb0c6ff);
  static const tableOnPrimary = Color(0xff152e60);
  static const tableOnSurface = Color(0xffe2e2e9);
  // Whose turn it is, on the table and its seats. The next player reuses the
  // table's button colors.
  static const currentTurn = Color(0xffffd740);
  static const onCurrentTurn = Color(0xff000000);

  // Text styles.
  static const display = TextStyle(fontFamily: 'Permanent Marker', fontSize: 48);
  static const title = TextStyle(fontFamily: 'Permanent Marker', fontSize: 32);
  static const button = TextStyle(fontSize: 20, fontWeight: FontWeight.w700);
  static const body = TextStyle(fontSize: 16);
  static const caption = TextStyle(fontSize: 12);

  // Spacing scale (multiples of 4).
  static const xs = 4.0;
  static const s = 8.0;
  static const m = 16.0;
  static const l = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
  static const xxxl = 64.0;
}

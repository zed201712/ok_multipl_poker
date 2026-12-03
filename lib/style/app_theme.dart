import 'package:flutter/material.dart';

import 'design_system.dart';
import 'palette.dart';

/// Turns [DesignSystem] into the app's [ThemeData].
ThemeData buildAppTheme(Palette palette) {
  final theme = ThemeData.from(
    colorScheme: ColorScheme.fromSeed(
      seedColor: DesignSystem.seed,
      surface: palette.backgroundMain,
    ).copyWith(
      primary: DesignSystem.primary,
      onPrimary: DesignSystem.onPrimary,
      primaryContainer: DesignSystem.primaryContainer,
      onPrimaryContainer: DesignSystem.onPrimaryContainer,
    ),
    textTheme: TextTheme(
      displaySmall: DesignSystem.display,
      headlineSmall: DesignSystem.title,
      labelLarge: DesignSystem.button,
      bodyLarge: DesignSystem.body,
      bodyMedium: TextStyle(color: palette.ink),
      bodySmall: DesignSystem.caption,
    ),
    useMaterial3: true,
  ).copyWith(
    extensions: const [
      GameTableColors(
        table: DesignSystem.table,
        onTable: DesignSystem.onTable,
        currentTurn: DesignSystem.currentTurn,
        onCurrentTurn: DesignSystem.onCurrentTurn,
        nextTurn: DesignSystem.tablePrimary,
        onNextTurn: DesignSystem.tableOnPrimary,
      ),
    ],
  );
  // Buttons not yet moved to MyButton (see "尚未套用" in
  // docs/specs/design-system.md) keep their previous 14 / w500 label.
  final legacyLabel = theme.textTheme.titleSmall;
  return theme.copyWith(
    elevatedButtonTheme: ElevatedButtonThemeData(
      style: ElevatedButton.styleFrom(textStyle: legacyLabel),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: legacyLabel),
    ),
  );
}

/// The theme for buttons on the dark game table: the seed's dark scheme, so
/// enabled and disabled buttons stand out from the table. Text styles stay
/// those of [base].
ThemeData buildTableTheme(ThemeData base) {
  return base.copyWith(
    colorScheme: ColorScheme.fromSeed(
      seedColor: DesignSystem.seed,
      brightness: Brightness.dark,
    ).copyWith(
      primary: DesignSystem.tablePrimary,
      onPrimary: DesignSystem.tableOnPrimary,
      onSurface: DesignSystem.tableOnSurface,
    ),
  );
}

/// Colors for the game table and the seats around it, which have no
/// [ColorScheme] role.
class GameTableColors extends ThemeExtension<GameTableColors> {
  final Color table;
  final Color onTable;

  /// The player whose turn it is.
  final Color currentTurn;
  final Color onCurrentTurn;

  /// The player who plays next (Poker 99).
  final Color nextTurn;
  final Color onNextTurn;

  const GameTableColors({
    required this.table,
    required this.onTable,
    required this.currentTurn,
    required this.onCurrentTurn,
    required this.nextTurn,
    required this.onNextTurn,
  });

  @override
  GameTableColors copyWith({
    Color? table,
    Color? onTable,
    Color? currentTurn,
    Color? onCurrentTurn,
    Color? nextTurn,
    Color? onNextTurn,
  }) =>
      GameTableColors(
        table: table ?? this.table,
        onTable: onTable ?? this.onTable,
        currentTurn: currentTurn ?? this.currentTurn,
        onCurrentTurn: onCurrentTurn ?? this.onCurrentTurn,
        nextTurn: nextTurn ?? this.nextTurn,
        onNextTurn: onNextTurn ?? this.onNextTurn,
      );

  @override
  GameTableColors lerp(GameTableColors? other, double t) => other == null
      ? this
      : GameTableColors(
          table: Color.lerp(table, other.table, t)!,
          onTable: Color.lerp(onTable, other.onTable, t)!,
          currentTurn: Color.lerp(currentTurn, other.currentTurn, t)!,
          onCurrentTurn: Color.lerp(onCurrentTurn, other.onCurrentTurn, t)!,
          nextTurn: Color.lerp(nextTurn, other.nextTurn, t)!,
          onNextTurn: Color.lerp(onNextTurn, other.onNextTurn, t)!,
        );
}

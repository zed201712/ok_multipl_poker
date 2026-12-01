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
  );
  // Buttons not yet moved to MyButton (game screens are a scaled 896x414
  // layout) keep their previous 14 / w500 label instead of the 20 bold one.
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

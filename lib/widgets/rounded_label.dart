import 'package:flutter/material.dart';

class RoundedLabel extends StatelessWidget {
  final String title;

  const RoundedLabel({super.key, required this.title});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Chip(
      label: Text(title),
      backgroundColor: theme.colorScheme.surfaceContainerHighest,
      // titleSmall keeps the label at its previous size; the chip default
      // (labelLarge) is the 20 bold button style.
      labelStyle: theme.textTheme.titleSmall!.copyWith(color: theme.colorScheme.onSurface),
      shape: const StadiumBorder(side: BorderSide.none),
    );
  }
}

import 'package:flutter/material.dart';

import '../style/app_theme.dart';

/// The solid game table the cards sit on, so the background art does not show
/// through under them. See docs/specs/design-system.md「牌桌」.
class GameTable extends StatelessWidget {
  final Widget child;

  const GameTable({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: Theme.of(context).extension<GameTableColors>()!.table,
        borderRadius: const BorderRadius.all(Radius.circular(40)),
      ),
      child: child,
    );
  }
}

/// Gives the buttons in [child] the colors for sitting on the dark table.
/// See docs/specs/design-system.md「牌桌」.
class GameTableTheme extends StatelessWidget {
  final Widget child;

  const GameTableTheme({required this.child, super.key});

  @override
  Widget build(BuildContext context) {
    return Theme(data: buildTableTheme(Theme.of(context)), child: child);
  }
}

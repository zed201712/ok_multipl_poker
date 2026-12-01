import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:ok_multipl_poker/widgets/rounded_label.dart';

void main() {
  final theme = buildAppTheme(Palette());

  testWidgets('標題標籤：中性容器底、onSurface 字、沒有框線', (tester) async {
    await tester.pumpWidget(MaterialApp(
      theme: theme,
      home: const Scaffold(body: Center(child: RoundedLabel(title: '棄牌堆'))),
    ));

    final chip = tester.widget<Chip>(find.byType(Chip));
    expect(chip.backgroundColor, theme.colorScheme.surfaceContainerHighest);
    expect(chip.labelStyle!.color, theme.colorScheme.onSurface);
    expect((chip.shape! as StadiumBorder).side, BorderSide.none);
  });
}

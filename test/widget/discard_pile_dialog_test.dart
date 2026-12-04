import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/game_internals/playing_card.dart';
import 'package:ok_multipl_poker/play_session/discard_pile_dialog.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:ok_multipl_poker/widgets/rounded_label.dart';
import 'package:provider/provider.dart';

void main() {
  final palette = Palette();
  final theme = buildAppTheme(palette);
  final cards = [PlayingCard.fromString('C3'), PlayingCard.fromString('H13')];

  Future<void> openDialog(WidgetTester tester, {String? title}) async {
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider.value(value: palette),
        Provider(create: (_) => SettingsController(store: MemoryOnlySettingsPersistence())),
      ],
      child: MaterialApp(
        theme: theme,
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => showDialog<void>(context: context, builder: (_) => DiscardPileDialog(cards: cards, title: title)),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    ));
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('背景維持 backgroundSettings', (tester) async {
    await openDialog(tester);
    expect(tester.widget<Dialog>(find.byType(Dialog)).backgroundColor, palette.backgroundSettings);
  });

  testWidgets('顯示「棄牌堆」標籤', (tester) async {
    await openDialog(tester);
    expect(find.widgetWithText(RoundedLabel, 'game.discard_pile'), findsOneWidget);
  });

  testWidgets('傳入標題時顯示傳入的標籤', (tester) async {
    await openDialog(tester, title: 'sevens.my_covered_cards');
    expect(find.widgetWithText(RoundedLabel, 'sevens.my_covered_cards'), findsOneWidget);
    expect(find.text('game.discard_pile'), findsNothing);
  });

  testWidgets('「關閉」是次要按鈕', (tester) async {
    await openDialog(tester);
    final close = find.widgetWithText(MyButton, 'common.close');
    expect(close, findsOneWidget);
    final fill = tester.widget<Material>(find.descendant(of: close, matching: find.byType(Material)).first).color;
    expect(fill, theme.colorScheme.primaryContainer);
  });

  testWidgets('點「關閉」關掉 dialog', (tester) async {
    await openDialog(tester);
    await tester.tap(find.text('common.close'));
    await tester.pumpAndSettle();
    expect(find.byType(DiscardPileDialog), findsNothing);
  });
}

import 'package:easy_localization/easy_localization.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/settings/onboarding_sheet.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  final palette = Palette();
  final theme = buildAppTheme(palette);
  late SettingsController settings;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    await EasyLocalization.ensureInitialized();
  });

  Future<void> pumpSheet(WidgetTester tester) async {
    settings = SettingsController(store: MemoryOnlySettingsPersistence());
    await tester.runAsync(() async {
      await tester.pumpWidget(EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('zh'), Locale('ja')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        useOnlyLangCode: true,
        child: MultiProvider(
          providers: [Provider.value(value: palette), Provider.value(value: settings)],
          child: Builder(
            builder: (context) => MaterialApp(
              theme: theme,
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              locale: context.locale,
              home: const Scaffold(body: OnboardingSheet()),
            ),
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();
  }

  testWidgets('背景維持 backgroundSettings', (tester) async {
    await pumpSheet(tester);
    final box = tester.widget<Container>(find.descendant(of: find.byType(OnboardingSheet), matching: find.byType(Container)).first);
    expect((box.decoration! as BoxDecoration).color, palette.backgroundSettings);
  });

  testWidgets('標題用 title 級（32、Permanent Marker）', (tester) async {
    await pumpSheet(tester);
    final style = tester.widget<Text>(find.text('welcome'.tr())).style!;
    expect(style.fontSize, 32);
    expect(style.fontFamily, 'Permanent Marker');
  });

  testWidgets('「開始玩吧!」是主要按鈕', (tester) async {
    await pumpSheet(tester);
    final button = find.widgetWithText(MyButton, 'lets_play'.tr());
    expect(button, findsOneWidget);
    final fill = tester.widget<Material>(find.descendant(of: button, matching: find.byType(Material)).first).color;
    expect(fill, theme.colorScheme.primary);
  });

  testWidgets('輸入框標籤用 onSurface，框線用 onSurfaceVariant', (tester) async {
    await pumpSheet(tester);
    final decoration = tester.widget<TextField>(find.byType(TextField)).decoration!;
    expect(decoration.labelStyle!.color, theme.colorScheme.onSurface);
    expect(decoration.enabledBorder!.borderSide.color, theme.colorScheme.onSurfaceVariant);
  });

  testWidgets('點「開始玩吧!」完成 onboarding', (tester) async {
    await pumpSheet(tester);
    await tester.tap(find.byType(MyButton));
    await tester.pump();
    expect(settings.hasCompletedOnboarding.value, isTrue);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:provider/provider.dart';
import 'package:provider/single_child_widget.dart';

/// 對局元件測試共用的外框：Palette、SettingsController（牌面主題）與 app theme。
/// 多 pump 一次，讓 SettingsController 載入設定的計時器跑完。
Future<void> pumpTable(WidgetTester tester, Widget child, {List<SingleChildWidget> extra = const []}) async {
  final palette = Palette();
  await tester.pumpWidget(MultiProvider(
    providers: [
      Provider.value(value: palette),
      Provider(create: (_) => SettingsController(store: MemoryOnlySettingsPersistence())),
      ...extra,
    ],
    child: MaterialApp(
      theme: buildAppTheme(palette),
      home: Scaffold(body: child),
    ),
  ));
  await tester.pump(const Duration(milliseconds: 1));
}

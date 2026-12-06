import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:logging/logging.dart';
import 'package:ok_multipl_poker/firestore_log/firestore_log.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/settings/settings_screen.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// docs/specs/settings.md「設定畫面」的 Copy log 列；內容見 docs/specs/firestore-log.md
void main() {
  final palette = Palette();
  late FirestoreLog log;

  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    PackageInfo.setMockInitialValues(
      appName: 'poker',
      packageName: 'ok.poker',
      version: '0.0.1',
      buildNumber: '1',
      buildSignature: '',
    );
    await EasyLocalization.ensureInitialized();
  });

  tearDown(() => log.dispose());

  testWidgets('點 Copy log 把標頭與紀錄放進剪貼簿，並顯示筆數', (tester) async {
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (call) async {
      if (call.method == 'Clipboard.setData') copied = (call.arguments as Map)['text'] as String;
      return null;
    });
    tester.view.physicalSize = const Size(1080, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    log = FirestoreLog();
    Logger(FirestoreLog.loggerName).info(FirestoreSnapshotLog.document('room', 'rooms/r1', {'state': 'open'}));

    await tester.runAsync(() async {
      await tester.pumpWidget(EasyLocalization(
        supportedLocales: const [Locale('en'), Locale('zh'), Locale('ja')],
        path: 'assets/translations',
        fallbackLocale: const Locale('en'),
        useOnlyLangCode: true,
        child: MultiProvider(
          providers: [
            Provider.value(value: palette),
            Provider.value(value: SettingsController(store: MemoryOnlySettingsPersistence())),
            Provider.value(value: log),
            Provider<FirebaseAuth>.value(value: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'u1'))),
          ],
          child: Builder(
            builder: (context) => MaterialApp(
              theme: buildAppTheme(palette),
              localizationsDelegates: context.localizationDelegates,
              supportedLocales: context.supportedLocales,
              locale: context.locale,
              home: const SettingsScreen(),
            ),
          ),
        ),
      ));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pumpAndSettle();

    await tester.tap(find.text('copy_log'.tr()));
    await tester.pumpAndSettle();

    expect(copied, startsWith('== Firestore log =='));
    expect(copied, contains('app: 0.0.1+1'));
    expect(copied, contains('uid: u1'));
    expect(copied, contains('[room] rooms/r1\n  state: open\n'));
    expect(find.text('log_copied'.tr(args: ['1'])), findsOneWidget);
  });
}

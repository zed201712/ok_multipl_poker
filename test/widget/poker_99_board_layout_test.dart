// 依據 docs/specs/poker-99-board.md「對局中佈局」：自己列的手牌由下往上排，距畫面下緣 22（牌桌下緣再留 16）。
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/audio/audio_controller.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:ok_multipl_poker/play_session/poker_99_board_widget.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:provider/provider.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

void main() {
  testWidgets('自己的手牌由下往上排，距畫面下緣 22', (tester) async {
    tester.view.physicalSize = Poker99BoardWidget.designSize;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final palette = Palette();
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<FirebaseFirestore>.value(value: FakeFirebaseFirestore()),
        Provider<FirebaseAuth>.value(value: MockFirebaseAuth(signedIn: true)),
        Provider.value(value: palette),
        Provider(create: (_) => SettingsController(store: MemoryOnlySettingsPersistence())),
        Provider(create: (_) => AudioController()),
      ],
      child: MaterialApp(
        theme: buildAppTheme(palette),
        home: const Poker99BoardWidget(),
      ),
    ));
    await tester.pump();

    // 配對房間
    await tester.tap(find.byType(MyButton).first);
    await _settle(tester);

    // 開始（只有自己一人時進單機牌局）
    await tester.tap(find.byType(MyButton).first);
    await _settle(tester);

    final cards = find.byType(PlayingCardImageWidget);
    expect(cards, findsWidgets);

    final cardBottom = tester.getRect(cards.last).bottom;
    final boardBottom = tester.getRect(find.byType(Poker99BoardWidget)).bottom;
    expect(boardBottom - cardBottom, closeTo(22, 0.5));

    // 卸下牌局停止 AI，再讓 SettingsController 與 AI 排的計時器跑完
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
  });
}

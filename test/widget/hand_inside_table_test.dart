// 依據 docs/specs/big-two-board.md「對局版面」與 poker-99-board.md「對局中佈局」：
// 按鈕列與手牌在牌桌內，距牌桌左右與下緣各 16，用牌桌上的按鈕配色。
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/audio/audio_controller.dart';
import 'package:ok_multipl_poker/play_session/big_two_board_widget.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:ok_multipl_poker/play_session/poker_99_board_widget.dart';
import 'package:ok_multipl_poker/play_session/selectable_player_hand_widget.dart';
import 'package:ok_multipl_poker/play_session/sevens_board_widget.dart';
import 'package:ok_multipl_poker/play_session/sevens_play_area.dart';
import 'package:ok_multipl_poker/play_session/sevens_table_grid.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:ok_multipl_poker/widgets/game_table.dart';
import 'package:provider/provider.dart';

Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
    await tester.pump();
  }
}

/// 開一局單機牌局（配對 → 開始），回傳之後由呼叫者檢查版面。
Future<void> _startSoloGame(WidgetTester tester, Widget board) async {
  tester.view.physicalSize = BigTwoBoardWidget.designSize;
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
    child: MaterialApp(theme: buildAppTheme(palette), home: board),
  ));
  await tester.pump();
  await tester.tap(find.byType(MyButton).first); // 配對房間
  await _settle(tester);
  await tester.tap(find.byType(MyButton).first); // 開始
  await _settle(tester);
}

Future<void> _tearDown(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 1));
}

void _expectHandInsideTable(WidgetTester tester) {
  final table = tester.getRect(find.byType(GameTable));
  final hand = find.descendant(
      of: find.byType(SelectablePlayerHandWidget), matching: find.byType(PlayingCardImageWidget));
  expect(hand, findsWidgets);
  for (final e in hand.evaluate()) {
    final r = tester.getRect(find.byWidget(e.widget));
    expect(r.left, greaterThanOrEqualTo(table.left + 16 - 0.01), reason: '手牌左緣在牌桌內');
    expect(r.right, lessThanOrEqualTo(table.right - 16 + 0.01), reason: '手牌右緣在牌桌內');
    expect(r.bottom, lessThanOrEqualTo(table.bottom - 16 + 0.01), reason: '手牌下緣在牌桌內');
  }
  expect(find.ancestor(of: find.byType(SelectablePlayerHandWidget), matching: find.byType(GameTableTheme)),
      findsOneWidget,
      reason: '按鈕列用牌桌上的按鈕配色');
}

void main() {
  testWidgets('大老二：按鈕列與手牌在牌桌內', (tester) async {
    await _startSoloGame(tester, const BigTwoBoardWidget());
    _expectHandInsideTable(tester);
    await _tearDown(tester);
  });

  testWidgets('Poker 99：按鈕列與手牌在牌桌內', (tester) async {
    await _startSoloGame(tester, const Poker99BoardWidget());
    _expectHandInsideTable(tester);
    await _tearDown(tester);
  });

  testWidgets('接龍：四列接龍、蓋牌鈕與手牌在牌桌內', (tester) async {
    await _startSoloGame(tester, const SevensBoardWidget());
    final table = tester.getRect(find.byType(GameTable));
    final inside = [
      find.byType(SevensTableGrid),
      find.widgetWithText(MyButton, 'sevens.cover'),
      find.descendant(of: find.byType(SevensPlayArea), matching: find.byType(PlayingCardImageWidget)),
    ];
    for (final finder in inside) {
      expect(finder, findsWidgets);
      for (final e in finder.evaluate()) {
        final r = tester.getRect(find.byWidget(e.widget));
        expect(table.inflate(0.01).contains(r.topLeft) && table.inflate(0.01).contains(r.bottomRight), isTrue,
            reason: '$finder 在牌桌內：$r／$table');
      }
    }
    expect(find.ancestor(of: find.widgetWithText(MyButton, 'sevens.cover'), matching: find.byType(GameTableTheme)),
        findsOneWidget,
        reason: '蓋牌鈕用牌桌上的按鈕配色');
    await _tearDown(tester);
  });
}

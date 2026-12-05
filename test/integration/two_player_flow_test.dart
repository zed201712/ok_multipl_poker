import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ok_multipl_poker/audio/audio_controller.dart';
import 'package:ok_multipl_poker/audio/sounds.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/play_session/game_result_panel.dart';
import 'package:ok_multipl_poker/play_session/matching_screen.dart';
import 'package:ok_multipl_poker/play_session/play_session_screen.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/app_theme.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:ok_multipl_poker/style/palette.dart';
import 'package:provider/provider.dart';

/// 整合測試（經過畫面）：兩個玩家各開一個 app，共用一個 Firestore，連打兩局大老二。
///
/// 第 1 局加入者先離開、並在對方還在結算時馬上重新配對；第 2 局房主先離開。
/// 依據 docs/specs/result-panel.md「有人離開」、room.md「配對：我該待哪間」「離開房間」。
/// 主選單用替身；「打到結束」直接把房間的牌局寫成結束（出牌由 bot_vs_online_test 與屬性測試涵蓋）。
void main() {
  late FakeFirebaseFirestore store;
  final routers = <String, GoRouter>{};

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump(const Duration(milliseconds: 100)); // 讓換頁的轉場播完，離開的頁面才會移除
    }
  }

  Widget app(String uid, Palette palette) {
    final router = GoRouter(routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('menu')),
      GoRoute(
          path: '/match', builder: (_, state) => MatchingScreen(game: GameType.fromId(state.uri.queryParameters['game']))),
      GoRoute(path: '/play', builder: (_, state) => PlaySessionScreen(roomId: state.uri.queryParameters['room'])),
    ]);
    routers[uid] = router;
    return Expanded(
      key: ValueKey('app_$uid'),
      child: MultiProvider(
        providers: [
          Provider<FirebaseFirestore>.value(value: store),
          Provider<FirebaseAuth>.value(value: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: uid, displayName: uid))),
          Provider.value(value: palette),
          Provider(create: (_) => SettingsController(store: MemoryOnlySettingsPersistence())),
          Provider<AudioController>.value(value: _SilentAudio()),
        ],
        child: MaterialApp.router(theme: buildAppTheme(palette), routerConfig: router),
      ),
    );
  }

  Future<void> pumpApps(WidgetTester tester) async {
    tester.view.physicalSize = const Size(2400, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    store = FakeFirebaseFirestore();
    final palette = Palette();
    await tester.pumpWidget(Directionality(
      textDirection: TextDirection.ltr,
      child: Row(children: [app('a', palette), app('b', palette)]),
    ));
    await settle(tester);
  }

  Finder inApp(String uid, Finder finder) => find.descendant(of: find.byKey(ValueKey('app_$uid')), matching: finder);

  Finder panel(String uid) => inApp(uid, find.byType(GameResultPanel));

  /// [uid] 畫面上文字是 [label] 的按鈕；[inPanel] 只找結算面板裡的。巢狀的 widgetWithText 在兩張牌桌上太慢，所以由文字往上找。
  Finder button(String uid, String label, {bool inPanel = false}) => find.ancestor(
      of: find.descendant(of: inPanel ? panel(uid) : find.byKey(ValueKey('app_$uid')), matching: find.text(label)),
      matching: find.byType(MyButton));

  Future<void> tapButton(WidgetTester tester, String uid, String label, {bool inPanel = false}) async {
    await tester.tap(button(uid, label, inPanel: inPanel));
    await settle(tester);
  }

  Future<void> go(WidgetTester tester, String uid, String location) async {
    routers[uid]!.go(location);
    await settle(tester);
  }

  Future<List<QueryDocumentSnapshot<Map<String, dynamic>>>> rooms(WidgetTester tester) async =>
      (await tester.runAsync(() => store.collection('rooms').get()))!.docs;

  Future<Map<String, dynamic>> room(WidgetTester tester, String roomId) async =>
      (await tester.runAsync(() => store.collection('rooms').doc(roomId).get()))!.data()!;

  /// 把房間的牌局直接寫成結束，贏家是 [winner]。
  Future<void> finishGame(WidgetTester tester, String roomId, String winner) async {
    final body = jsonDecode((await room(tester, roomId))['body'] as String) as Map<String, dynamic>;
    body['gameStatus'] = 'finished';
    body['winner'] = winner;
    (body['customState'] as Map<String, dynamic>)['winner'] = winner;
    await tester.runAsync(() => store.collection('rooms').doc(roomId).update({'body': jsonEncode(body)}));
    await settle(tester);
    await tester.pump(const Duration(seconds: 3)); // 贏家的慶祝動畫
    await settle(tester);
  }

  void expectStillOnResult(WidgetTester tester, {required String viewer, required String left}) {
    expect(panel(viewer), findsOneWidget, reason: '$viewer 留在結算畫面');
    expect(inApp(viewer, find.byType(CircularProgressIndicator)), findsNothing, reason: '$viewer 沒有卡在轉圈');
    expect(find.descendant(of: inApp(viewer, find.byKey(GameResultPanel.rowKey(left))), matching: find.text('game.left')),
        findsOneWidget, reason: '$left 那列標「已離開」');
    final restart = tester.widget<MyButton>(button(viewer, 'game.restart', inPanel: true));
    expect(restart.onPressed, isNull, reason: '有人離開，重新開始失效');
  }

  testWidgets('兩人連打兩局：第 1 局加入者先走並馬上重新配對，第 2 局房主先走，留下的人都看得到結算', (tester) async {
    await pumpApps(tester);

    // ── 第 1 局：A 開房（房主），B 快速配對加入，B 按開始 ──
    await go(tester, 'a', '/match?game=big_two');
    await go(tester, 'b', '/match');
    final firstId = (await rooms(tester)).single.id;
    expect((await room(tester, firstId))['participants'], hasLength(2), reason: 'B 加入 A 的房');
    await tapButton(tester, 'b', 'start');

    expect(inApp('a', find.byType(PlaySessionScreen)), findsOneWidget);
    expect(inApp('b', find.byType(PlaySessionScreen)), findsOneWidget);
    await finishGame(tester, firstId, 'a');
    expect(panel('a'), findsOneWidget);
    expect(panel('b'), findsOneWidget);

    // ① 加入者 B 先離開
    await tapButton(tester, 'b', 'leave', inPanel: true);
    expect(inApp('b', find.text('menu')), findsOneWidget);
    expectStillOnResult(tester, viewer: 'a', left: 'b');
    expect((await room(tester, firstId))['seats'], ['a'], reason: '房間還在，只剩 A');

    // ② B 馬上再按大老二，A 還在結算
    await go(tester, 'b', '/match?game=big_two');
    final secondId = (await rooms(tester)).map((d) => d.id).singleWhere((id) => id != firstId);
    final second = await room(tester, secondId);
    expect(second['state'], 'open');
    expect(second['managerUid'], 'b', reason: 'B 開了新房，沒有被拉進 A 那間');
    expect((await room(tester, firstId))['seats'], ['a']);
    expectStillOnResult(tester, viewer: 'a', left: 'b');

    // ③ A 離開：舊房被刪
    await tapButton(tester, 'a', 'leave', inPanel: true);
    expect(inApp('a', find.text('menu')), findsOneWidget);
    expect((await rooms(tester)).map((d) => d.id), [secondId], reason: 'A 那間被刪，只剩 B 的房');

    // ── 第 2 局：A 快速配對加入 B 的房，A 按開始 ──
    await go(tester, 'a', '/match');
    expect((await room(tester, secondId))['participants'], hasLength(2), reason: 'A 加入 B 的房');
    await tapButton(tester, 'a', 'start');

    // ④ 新房號、新牌局
    for (final uid in ['a', 'b']) {
      expect(inApp(uid, find.byType(PlaySessionScreen)), findsOneWidget);
      expect(tester.widget<PlaySessionScreen>(inApp(uid, find.byType(PlaySessionScreen))).roomId, secondId);
      expect(panel(uid), findsNothing, reason: '看不到上一局的結算');
    }
    final dealt = jsonDecode((await room(tester, secondId))['body'] as String) as Map<String, dynamic>;
    final dealtState = dealt['customState'] as Map<String, dynamic>;
    final hands = (dealtState['participants'] as List).cast<Map<String, dynamic>>().map((p) => (p['cards'] as List).length);
    expect(dealtState['discardCards'], isEmpty, reason: '新牌局，沒有上一局出過的牌');
    expect(hands.reduce((x, y) => x + y), 52, reason: '整副牌重新發給所有座位');

    await finishGame(tester, secondId, 'a'); // 贏家與已離開不放同一列：測試沒載入翻譯，兩個 key 字串並排會超出列寬
    expect(panel('a'), findsOneWidget);
    expect(panel('b'), findsOneWidget);

    // ⑤ 房主 B 先離開：房主交給 A
    await tapButton(tester, 'b', 'leave', inPanel: true);
    expect(inApp('b', find.text('menu')), findsOneWidget);
    expectStillOnResult(tester, viewer: 'a', left: 'b');
    expect((await room(tester, secondId))['managerUid'], 'a', reason: '房主交給留下的 A');

    // ⑥ A 離開：兩人都在主選單，沒有留下任何房間
    await tapButton(tester, 'a', 'leave', inPanel: true);
    expect(inApp('a', find.text('menu')), findsOneWidget);
    expect(inApp('b', find.text('menu')), findsOneWidget);
    expect(await rooms(tester), isEmpty);

    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6)); // 控制器的週期計時器
  });
}

/// 贏家的慶祝會播音效；測試環境沒有 audioplayers 的原生端。
class _SilentAudio implements AudioController {
  @override
  void playSfx(SfxType type) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

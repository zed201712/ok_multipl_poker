import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fake_cloud_firestore/fake_cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_auth_mocks/firebase_auth_mocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/play_session/matching_screen.dart';
import 'package:ok_multipl_poker/settings/persistence/memory_settings_persistence.dart';
import 'package:ok_multipl_poker/settings/settings.dart';
import 'package:ok_multipl_poker/style/my_button.dart';
import 'package:provider/provider.dart';

/// 共用的等待畫面，見 docs/specs/room.md「等待畫面」。
void main() {
  late FakeFirebaseFirestore store;

  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 50)));
      await tester.pump();
    }
  }

  Future<void> tearDownTree(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 6)); // 控制器的週期計時器
  }

  Future<void> pumpMatching(WidgetTester tester, GameType? game) async {
    store = FakeFirebaseFirestore();
    final router = GoRouter(initialLocation: '/match', routes: [
      GoRoute(path: '/', builder: (_, _) => const Text('menu')),
      GoRoute(path: '/match', builder: (_, _) => MatchingScreen(game: game)),
      GoRoute(path: '/play', builder: (_, state) => Text('play room=${state.uri.queryParameters['room']}')),
    ]);
    await tester.pumpWidget(MultiProvider(
      providers: [
        Provider<FirebaseFirestore>.value(value: store),
        Provider<FirebaseAuth>.value(value: MockFirebaseAuth(signedIn: true, mockUser: MockUser(uid: 'me'))),
        Provider(create: (_) => SettingsController(store: MemoryOnlySettingsPersistence())),
      ],
      child: MaterialApp.router(routerConfig: router),
    ));
    await settle(tester);
  }

  testWidgets('按大老二：開房後顯示人數；只有自己按開始 → 離開房間、進不帶房號的大老二桌（單機）', (tester) async {
    await pumpMatching(tester, GameType.bigTwo);
    expect(find.text('bigtwo'), findsOneWidget, reason: '有房間後顯示遊戲名');
    expect(find.widgetWithText(MyButton, 'start'), findsOneWidget);

    await tester.tap(find.widgetWithText(MyButton, 'start'));
    await settle(tester);

    expect(find.text('play room=null'), findsOneWidget);
    final rooms = await tester.runAsync(() => store.collection('rooms').get());
    expect(rooms!.docs, isEmpty, reason: '只剩自己的房被刪除');
    await tearDownTree(tester);
  });

  testWidgets('快速配對：開的是快速配對房 → 標題顯示快速配對，不顯示遊戲名', (tester) async {
    await pumpMatching(tester, null);
    expect(find.text('quick_match'), findsOneWidget);
    expect(find.text('bigtwo'), findsNothing);
    await tearDownTree(tester);
  });

  testWidgets('房間開打 → 帶房號進那款遊戲的桌', (tester) async {
    await pumpMatching(tester, GameType.bigTwo);
    final room = (await tester.runAsync(() => store.collection('rooms').get()))!.docs.single;

    await tester.runAsync(() => room.reference.update({'state': 'playing'}));
    await settle(tester);

    expect(find.text('play room=${room.id}'), findsOneWidget);
    await tearDownTree(tester);
  });
}

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ok_multipl_poker/entities/big_two_player.dart';
import 'package:ok_multipl_poker/entities/big_two_state.dart';
import 'package:ok_multipl_poker/entities/participant_info.dart';
import 'package:ok_multipl_poker/entities/room.dart';
import 'package:ok_multipl_poker/game_internals/big_two_delegate.dart';
import 'package:ok_multipl_poker/play_session/big_two_board_card_area.dart';
import 'package:ok_multipl_poker/play_session/playing_card_image_widget.dart';
import 'package:provider/provider.dart';

import 'table_test_harness.dart';

/// 桌面出牌區與出牌動畫（docs/specs/big-two-board.md「桌面出牌區」）。
void main() {
  const me = 'me', left = 'bot2';
  const fromMe = Offset(0, 216), fromLeft = Offset(-396, 38);
  Offset flyFrom(String uid) => uid == me ? fromMe : fromLeft;

  final players = [
    BigTwoPlayer(uid: me, name: 'Me', cards: const []),
    BigTwoPlayer(uid: left, name: 'Bot2', cards: const []),
  ];
  BigTwoState state({List<String> hand = const [], String by = '', String type = '', List<String> discard = const []}) =>
      BigTwoState(
        participants: players,
        seats: const [me, left],
        currentPlayerId: me,
        lastPlayedHand: hand,
        lastPlayedById: by,
        lockedHandType: type,
        discardCards: discard,
      );

  final notifier = ValueNotifier<BigTwoState>(state());
  Future<void> pumpArea(WidgetTester tester, BigTwoState initial) async {
    notifier.value = initial;
    await pumpTable(tester, 
      ValueListenableBuilder<BigTwoState>(
        valueListenable: notifier,
        builder: (context, s, _) => Provider.value(
          value: s,
          child: SizedBox(width: 688, height: 148, child: BigTwoBoardCardArea(flyFrom: flyFrom)),
        ),
      ),
    );
  }

  Offset flight(WidgetTester tester) {
    final t = tester.widget<Transform>(find.byKey(BigTwoBoardCardArea.flightKey)).transform.getTranslation();
    return Offset(t.x, t.y);
  }

  testWidgets('中央顯示上一手（預設尺寸），下方一行「牌型 · 出牌的人」', (tester) async {
    await pumpArea(tester, state(hand: ['S3', 'H3'], by: left, type: 'Pair'));
    expect(find.byType(PlayingCardImageWidget), findsNWidgets(2));
    expect(tester.getSize(find.byType(PlayingCardImageWidget).first).width, PlayingCardImageWidget.defaultWidth);
    expect(find.text('patterns.pair · Bot2'), findsOneWidget);
  });

  testWidgets('有人 pass 後，文字仍是出牌的人', (tester) async {
    const right = 'bot3';
    final room = Room(
      roomId: 'r', creatorUid: me, managerUid: me, title: 'r', maxPlayers: 3, state: 'open', body: '',
      matchMode: '', visibility: 'public', randomizeSeats: false,
      participants: [ParticipantInfo(id: me, name: 'Me'), ParticipantInfo(id: left, name: 'Bot2'), ParticipantInfo(id: right, name: 'Bot3')],
    );
    final delegate = BigTwoDelegate();
    var s = BigTwoState(
      participants: [
        BigTwoPlayer(uid: me, name: 'Me', cards: const ['C3', 'D4']),
        BigTwoPlayer(uid: left, name: 'Bot2', cards: const ['S5']),
        BigTwoPlayer(uid: right, name: 'Bot3', cards: const ['S6']),
      ],
      seats: const [me, left, right],
      currentPlayerId: me,
    );
    s = delegate.processAction(room, s, 'play_cards', me, {'cards': ['C3']});
    s = delegate.processAction(room, s, 'pass_turn', left, {});

    await pumpArea(tester, s);
    expect(find.text('patterns.single · Me'), findsOneWidget);
  });

  testWidgets('棄牌堆的標示是卡背下方的文字', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: left, discard: ['D3']));
    expect(find.text('game.discard_pile'), findsOneWidget);
  });

  testWidgets('第一次顯示不播動畫', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: left, type: 'Single'));
    expect(flight(tester), Offset.zero);
  });

  testWidgets('對手出新的一手：從他的座位飛到中央，0.3 秒內結束', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: me, type: 'Single'));
    notifier.value = state(hand: ['S4'], by: left, type: 'Single');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    final mid = flight(tester);
    expect(mid.dx, lessThan(0), reason: '從左邊座位飛來');
    expect(mid.dx, greaterThan(fromLeft.dx));
    await tester.pump(const Duration(milliseconds: 200));
    expect(flight(tester), Offset.zero);
  });

  testWidgets('自己出新的一手：從手牌區（下方）飛上來', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: left, type: 'Single'));
    notifier.value = state(hand: ['S4'], by: me, type: 'Single');
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(flight(tester).dy, greaterThan(0));
  });

  testWidgets('換下一手時，前一手淡出飛向棄牌堆，0.2 秒後消失', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: me, type: 'Single'));
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsNothing);
    notifier.value = state(hand: ['S4'], by: left, type: 'Single', discard: ['S3']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsOneWidget);
    await tester.pump(const Duration(milliseconds: 150));
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsNothing);
  });

  testWidgets('新一輪清空上一手：只播前一手進棄牌堆', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: me, type: 'Single'));
    notifier.value = state(discard: ['S3']);
    await tester.pump();
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsOneWidget);
    expect(find.byKey(BigTwoBoardCardArea.flightKey), findsNothing);
    await tester.pumpAndSettle();
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsNothing);
  });

  testWidgets('其他欄位更新（上一手不變）不重播', (tester) async {
    await pumpArea(tester, state(hand: ['S3'], by: left, type: 'Single'));
    notifier.value = state(hand: ['S3'], by: left, type: 'Single', discard: ['D3']);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    expect(flight(tester), Offset.zero);
    expect(find.byKey(BigTwoBoardCardArea.leavingKey), findsNothing);
  });
}

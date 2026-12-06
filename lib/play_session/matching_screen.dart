import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:easy_localization/easy_localization.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';
import 'package:rxdart/rxdart.dart';

import '../debug_connection/connection_debug_overlay.dart';
import '../debug_connection/connection_snapshot.dart';
import '../entities/game_type.dart';
import '../entities/room.dart';
import '../entities/room_state.dart';
import '../multiplayer/firestore_room_state_controller.dart';
import '../settings/settings.dart';
import '../style/my_button.dart';
import '../widgets/background_image_widget.dart';

/// 遊戲桌的路由。
String gameRoute(GameType type) => switch (type) {
      GameType.bigTwo => '/play',
      GameType.poker99 => '/poker99',
      GameType.sevens => '/sevens',
      GameType.blackjack => '/blackjack',
    };

/// 主選單與等待畫面顯示的遊戲名。
String gameName(GameType type) => switch (type) {
      GameType.bigTwo => 'bigtwo'.tr(),
      GameType.poker99 => '99',
      GameType.sevens => 'sevens.title'.tr(),
      GameType.blackjack => 'blackjack.title'.tr(),
    };

/// 三款遊戲與快速配對共用的等待畫面，見 docs/specs/room.md「等待畫面」。
class MatchingScreen extends StatefulWidget {
  const MatchingScreen({super.key, this.game});

  /// 想玩的遊戲；null 是快速配對。
  final GameType? game;

  @override
  State<MatchingScreen> createState() => _MatchingScreenState();
}

class _MatchingScreenState extends State<MatchingScreen> {
  late final FirestoreRoomStateController _roomController;
  late final StreamSubscription<RoomState?> _roomStateSubscription;
  late final Stream<ConnectionSnapshot> _snapshots;

  @override
  void initState() {
    super.initState();
    _roomController = FirestoreRoomStateController(
      context.read<FirebaseFirestore>(),
      context.read<FirebaseAuth>(),
      context.read<SettingsController>(),
    );
    _roomController.startMatching(widget.game);
    _snapshots = Rx.combineLatest2(
      _roomController.roomsStream.startWith(const []),
      _roomController.roomStateStream,
      (List<Room> rooms, RoomState? roomState) => buildConnectionSnapshot(
        uid: _roomController.currentUserId,
        collection: _roomController.collectionName,
        roomState: roomState,
        rooms: rooms,
      ),
    );
    _roomStateSubscription = _roomController.roomStateStream.listen((roomState) {
      final room = roomState?.room;
      final type = GameType.fromId(room?.gameType);
      if (room?.state == 'playing' && type != null && mounted) {
        GoRouter.of(context).go('${gameRoute(type)}?room=${room!.roomId}');
      }
    });
  }

  @override
  void dispose() {
    _roomStateSubscription.cancel();
    _roomController.dispose(); // 不離開房間：開打時要帶著房間進遊戲桌
    super.dispose();
  }

  Future<void> _onStart(Room room) async {
    if (room.participants.length > 1) {
      await _roomController.requestStart();
      return;
    }
    // 只有自己：離開房間，進遊戲桌開單機局（docs/specs/bot-mode.md）
    final type = GameType.fromId(room.gameType) ?? widget.game ?? GameType.bigTwo;
    await _roomController.leaveMatching();
    if (mounted) GoRouter.of(context).go(gameRoute(type));
  }

  void _onLeave() {
    _roomController.leaveMatching();
    GoRouter.of(context).go('/');
  }

  @override
  Widget build(BuildContext context) {
    final settingsController = context.watch<SettingsController>();

    return BackgroundImageWidget(
      imagePath: settingsController.currentCardThemeManager.gameBackgroundImagePath,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: ConnectionDebugLayer(
          snapshots: _snapshots,
          child: StreamBuilder<RoomState?>(
            stream: _roomController.roomStateStream,
            builder: (context, snapshot) {
              final room = snapshot.data?.room;
              final type = GameType.fromId(room?.gameType);
              return Center(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (room == null)
                      const CircularProgressIndicator()
                    else ...[
                      if (room.quickMatch)
                        Text('quick_match'.tr(), style: const TextStyle(fontSize: 24))
                      else if (type != null)
                        Text(gameName(type), style: const TextStyle(fontSize: 24)),
                      Text('game.matching_status'.tr(args: [room.participants.length.toString()]),
                          textAlign: TextAlign.center),
                      const SizedBox(height: 20),
                      MyButton(onPressed: () => _onStart(room), child: Text('start'.tr())),
                    ],
                    const SizedBox(height: 20),
                    MyButton.secondary(onPressed: _onLeave, child: Text('leave'.tr())),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

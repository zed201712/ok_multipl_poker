import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:provider/provider.dart';

import '../settings/settings.dart';
import '../widgets/background_image_widget.dart';
import 'blackjack_board_widget.dart';

/// 21 點的外框：背景圖、對局版面、右下設定按鈕（docs/specs/blackjack-board.md「外框與進場」）。
class BlackjackPlaySessionScreen extends StatelessWidget {
  const BlackjackPlaySessionScreen({super.key, this.roomId});

  /// 路由的 `?room=`；null 時開單機局。
  final String? roomId;

  @override
  Widget build(BuildContext context) {
    final settingsController = context.watch<SettingsController>();

    return BackgroundImageWidget(
      imagePath: settingsController.currentCardThemeManager.gameBackgroundImagePath,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Column(
          children: [
            Expanded(child: BlackjackBoardWidget(roomId: roomId)),
            Align(
              alignment: Alignment.centerRight,
              child: InkResponse(
                onTap: () => GoRouter.of(context).push('/settings'),
                child: Image.asset(
                  'assets/images/settings.png',
                  width: 30,
                  height: 30,
                  semanticLabel: 'Settings',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

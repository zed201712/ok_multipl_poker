// Copyright 2023, the Flutter project authors. Please see the AUTHORS file
// for details. All rights reserved. Use of this source code is governed by a
// BSD-style license that can be found in the LICENSE file.

import 'package:flutter/foundation.dart';
import 'package:go_router/go_router.dart';
import 'package:ok_multipl_poker/entities/game_type.dart';
import 'package:ok_multipl_poker/play_session/matching_screen.dart';
import 'package:ok_multipl_poker/play_session/poker_99_board_widget.dart';
import 'package:ok_multipl_poker/play_session/poker_99_play_session_screen.dart';
import 'package:ok_multipl_poker/play_session/sevens_play_session_screen.dart';
import 'package:ok_multipl_poker/play_session/blackjack_play_session_screen.dart';
import 'package:provider/provider.dart';

import 'game_internals/score.dart';
import 'main_menu/main_menu_screen.dart';
import 'play_session/play_session_screen.dart';
import 'settings/settings_screen.dart';
import 'style/my_transition.dart';
import 'style/palette.dart';
import 'win_game/win_game_screen.dart';

/// The router describes the game's navigational hierarchy, from the main
/// screen through settings screens all the way to each individual level.
final router = GoRouter(
  routes: [
    GoRoute(
      path: '/',
      builder: (context, state) => const MainMenuScreen(key: Key('main menu')),
      routes: [
        GoRoute(
          path: 'play',
          pageBuilder: (context, state) => buildMyTransition<void>(
            key: const ValueKey('play'),
            color: context.watch<Palette>().backgroundPlaySession,
            child: PlaySessionScreen(key: const Key('level selection'), roomId: state.uri.queryParameters['room']),
          ),
          routes: [
            GoRoute(
              path: 'won',
              redirect: (context, state) {
                if (state.extra == null) {
                  // Trying to navigate to a win screen without any data.
                  // Possibly by using the browser's back button.
                  return '/';
                }

                // Otherwise, do not redirect.
                return null;
              },
              pageBuilder: (context, state) {
                final map = state.extra! as Map<String, dynamic>;
                final score = map['score'] as Score;

                return buildMyTransition<void>(
                  key: const ValueKey('won'),
                  color: context.watch<Palette>().backgroundPlaySession,
                  child: WinGameScreen(
                    score: score,
                    key: const Key('win game'),
                  ),
                );
              },
            ),
          ],
        ),
        GoRoute(
          path: 'poker99',
          builder: (context, state) =>
          Poker99PlaySessionScreen(key: const Key('poker99widget'), roomId: state.uri.queryParameters['room']),
        ),
        GoRoute(
          path: 'sevens',
          builder: (context, state) =>
          SevensPlaySessionScreen(key: const Key('sevens'), roomId: state.uri.queryParameters['room']),
        ),
        GoRoute(
          path: 'blackjack',
          builder: (context, state) =>
          BlackjackPlaySessionScreen(key: const Key('blackjack'), roomId: state.uri.queryParameters['room']),
        ),
        GoRoute(
          path: 'match',
          builder: (context, state) => MatchingScreen(
            key: const Key('match'),
            game: GameType.fromId(state.uri.queryParameters['game']),
          ),
        ),
        GoRoute(
          path: 'settings',
          builder: (context, state) =>
              const SettingsScreen(key: Key('settings')),
        ),
      ],
    ),
  ],
);

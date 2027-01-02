import 'dart:io';
import 'package:flutter/services.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/state/game_controller.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/board/board_view.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/home_screen.dart';
import 'package:gebeta/ui/screens/how_to_play_screen.dart';
import 'package:gebeta/ui/screens/opponent_select_screen.dart';
import 'package:gebeta/ui/screens/result_screen.dart';
import 'package:gebeta/ui/screens/settings_screen.dart';

import 'settle.dart';

class _FinishedGame extends GameController {
  @override
  GameUiState build() => GameUiState(
        game: GameState(
            holes: List<int>.filled(12, 0), pits: const [28, 20], player: 1),
        phase: Phase.gameOver,
        config: const GameConfig(mode: GameMode.vsAi, level: Level.novice),
        humanPlayer: 0,
        result: 0,
        finalPits: const [28, 20],
      );
}

/// Shows [screen] on the smallest target phone: 640 x 360 dp, landscape.
Future<void> open(WidgetTester tester, Widget screen,
    {bool finished = false}) async {
  tester.view.physicalSize = const Size(1280, 720);
  tester.view.devicePixelRatio = 2.0;
  // Status bar and navigation bar: 24 dp each (48 physical pixels).
  tester.view.padding = const FakeViewPadding(top: 48, bottom: 48);
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  await tester.pumpWidget(ProviderScope(
    overrides: [
      settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
      statsStoreProvider.overrideWithValue(FakeStatsStore()),
      savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
      if (finished) gameControllerProvider.overrideWith(() => _FinishedGame()),
    ],
    child: MaterialApp(theme: gebetaTheme(), home: screen),
  ));
  await tester.settle();
}

Future<void> checkTargets(WidgetTester tester) =>
    expectLater(tester, meetsGuideline(androidTapTargetGuideline));

/// Loads the app's own fonts, so text takes the same space as on a phone.
Future<void> loadFonts() async {
  const fonts = {
    'Baloo2': ['Baloo2-Bold', 'Baloo2-ExtraBold'],
    'Nunito': [
      'Nunito-Regular',
      'Nunito-SemiBold',
      'Nunito-Bold',
      'Nunito-ExtraBold',
    ],
  };
  for (final entry in fonts.entries) {
    final loader = FontLoader(entry.key);
    for (final name in entry.value) {
      final bytes = File('assets/fonts/$name.ttf').readAsBytesSync();
      loader.addFont(Future.value(ByteData.sublistView(bytes)));
    }
    await loader.load();
  }
}

void main() {
  setUpAll(loadFonts);
  const screens = <String, Widget>{
    'home': HomeScreen(),
    'opponent select': OpponentSelectScreen(),
    'how to play': HowToPlayScreen(),
    'settings': SettingsScreen(),
  };

  for (final entry in screens.entries) {
    testWidgets('${entry.key}: targets are at least 48 dp', (tester) async {
      final handle = tester.ensureSemantics();
      await open(tester, entry.value);
      await checkTargets(tester);
      handle.dispose();
    });
  }

  testWidgets('result: targets are at least 48 dp', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, const ResultScreen(), finished: true);
    await checkTargets(tester);
    handle.dispose();
  });

  testWidgets('game and pause menu: targets are at least 48 dp',
      (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, const GameScreen());
    final container =
        ProviderScope.containerOf(tester.element(find.byType(GameScreen)));
    container.read(gameControllerProvider.notifier).resumeGame(GameSnapshot(
          state: newGame(),
          config: const GameConfig(mode: GameMode.twoPlayers),
          humanPlayer: null,
          nextFirstPlayer: 1,
        ));
    await tester.settle();
    await checkTargets(tester);

    await tester.tap(find.byTooltip('Pause'));
    await tester.settle();
    await checkTargets(tester);
    handle.dispose();
  });

  testWidgets('holes are at least 48 dp on a very narrow board',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Center(
        child: SizedBox(
          width: 448,
          child: BoardView(
              state: newGame(), inputEnabled: true, onHoleTap: (_) {}),
        ),
      ),
    ));
    await tester.settle();
    for (var hole = 0; hole < 6; hole++) {
      final size = tester.getSize(find.byKey(ValueKey('hole-$hole')));
      expect(size.shortestSide, greaterThanOrEqualTo(48));
    }
  });
}

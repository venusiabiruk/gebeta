// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';
import 'package:gebeta/ui/screens/settings_screen.dart';
import 'package:gebeta/state/fakes.dart';

const twoPlayers = GameConfig(mode: GameMode.twoPlayers);

/// Pump frames for a while without waiting for endless animations to stop.
Future<void> pumpFor(WidgetTester tester, int milliseconds) async {
  var elapsed = 0;
  while (elapsed < milliseconds) {
    await tester.pump(const Duration(milliseconds: 50));
    elapsed += 50;
  }
}

GameSnapshot midGame() {
  return GameSnapshot(
    state: GameState(
      holes: const [6, 6, 2, 7, 1, 6, 1, 0, 6, 6, 0, 1],
      pits: const [6, 0],
      player: 1,
      turns: 1,
    ),
    config: twoPlayers,
    humanPlayer: null,
    nextFirstPlayer: 1,
  );
}

/// Opens the game screen on a landscape phone with a saved, running game.
Future<ProviderContainer> openGame(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1688, 780);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
        statsStoreProvider.overrideWithValue(FakeStatsStore()),
        settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
      ],
      child: MaterialApp(
        theme: gebetaTheme(),
        routes: {
          Routes.home: (_) => const Scaffold(body: Center(child: Text('HOME'))),
          Routes.settings: (_) => const SettingsScreen(),
        },
        home: const GameScreen(),
      ),
    ),
  );
  final container =
      ProviderScope.containerOf(tester.element(find.byType(GameScreen)));
  await container.read(savedGameStoreProvider).save(midGame());
  container.read(gameControllerProvider.notifier).resumeGame(midGame());
  await pumpFor(tester, 300);
  return container;
}

Future<void> openPauseMenu(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Pause'));
  await pumpFor(tester, 400);
  expect(find.text('Resume'), findsOneWidget);
}

void main() {
  testWidgets('the menu has the four buttons', (tester) async {
    await openGame(tester);
    await openPauseMenu(tester);

    expect(find.text('Resume'), findsOneWidget);
    expect(find.text('Restart'), findsOneWidget);
    expect(find.text('Settings'), findsOneWidget);
    expect(find.text('Quit to Home'), findsOneWidget);
  });

  testWidgets('Resume closes the menu and the game goes on', (tester) async {
    final container = await openGame(tester);
    await openPauseMenu(tester);
    expect(container.read(gameControllerProvider).paused, true);

    await tester.tap(find.text('Resume'));
    await pumpFor(tester, 400);

    expect(find.text('Resume'), findsNothing);
    final state = container.read(gameControllerProvider);
    expect(state.paused, false);
    expect(state.phase, Phase.awaitingInput);
    expect(state.game, midGame().state); // nothing was lost
  });

  testWidgets('Restart starts a new game with the same settings',
      (tester) async {
    final container = await openGame(tester);
    await openPauseMenu(tester);

    await tester.tap(find.text('Restart'));
    await pumpFor(tester, 600);

    expect(find.text('Resume'), findsNothing); // the menu is closed
    final state = container.read(gameControllerProvider);
    expect(state.config?.mode, GameMode.twoPlayers);
    expect(state.game.holes, List<int>.filled(12, 4));
    expect(state.game.turns, 0);
    expect(state.paused, false);
  });

  testWidgets('Settings opens, and Back returns to the menu', (tester) async {
    final container = await openGame(tester);
    await openPauseMenu(tester);

    await tester.tap(find.text('Settings'));
    await pumpFor(tester, 600);
    expect(find.text('Sound effects'), findsOneWidget);

    await tester.tap(find.byTooltip('Back'));
    await pumpFor(tester, 600);
    expect(find.text('Resume'), findsOneWidget); // the menu is still there
    expect(container.read(gameControllerProvider).paused, true);
  });

  testWidgets('Quit to Home asks first. Keep playing returns to the menu',
      (tester) async {
    final container = await openGame(tester);
    await openPauseMenu(tester);

    await tester.tap(find.text('Quit to Home'));
    await pumpFor(tester, 400);
    expect(find.text('Leave this game?'), findsOneWidget);
    expect(find.textContaining('progress is saved'), findsOneWidget);

    await tester.tap(find.text('Keep playing'));
    await pumpFor(tester, 400);
    expect(find.text('Leave this game?'), findsNothing);
    expect(find.text('Resume'), findsOneWidget);
    expect(container.read(gameControllerProvider).phase, Phase.awaitingInput);
  });

  testWidgets('Leave goes home and keeps the saved game', (tester) async {
    final container = await openGame(tester);
    await openPauseMenu(tester);

    await tester.tap(find.text('Quit to Home'));
    await pumpFor(tester, 400);
    await tester.tap(find.text('Leave'));
    await pumpFor(tester, 600);

    expect(find.text('HOME'), findsOneWidget);
    expect(container.read(gameControllerProvider).phase, Phase.idle);
    final saved = await container.read(savedGameStoreProvider).load();
    expect(saved, isNotNull); // Home can offer Resume
    expect(saved!.state, midGame().state);
  });
}

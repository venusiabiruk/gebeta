// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/services/stats_store.dart';
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/screens/result_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';

const vsNovice = GameConfig(
  mode: GameMode.vsAi,
  level: Level.novice,
  firstMove: FirstMove.human,
);
const twoPlayers = GameConfig(mode: GameMode.twoPlayers);

// Three finished games. The player to move has no seeds, so the other player
// keeps the seeds left on their side.
final player0Wins = GameState(
  holes: const [0, 0, 0, 0, 2, 2, 0, 0, 0, 0, 0, 0],
  pits: const [24, 20],
  player: 1,
); // final pits 28 and 20
final player1Wins = GameState(
  holes: const [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 2, 2],
  pits: const [20, 24],
  player: 0,
); // final pits 20 and 28
final drawn = GameState(
  holes: const [0, 0, 0, 0, 0, 4, 0, 0, 0, 0, 0, 0],
  pits: const [20, 24],
  player: 1,
); // final pits 24 and 24

/// Finishes a game through the controller, then shows the result screen.
Future<(ProviderContainer, FakeStatsStore)> openResult(
  WidgetTester tester,
  GameState end, {
  GameConfig config = vsNovice,
  bool reducedMotion = true,
}) async {
  tester.view.physicalSize = const Size(1688, 780);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      FakeAccessibilityFeatures(disableAnimations: reducedMotion);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  final stats = FakeStatsStore();
  final container = ProviderContainer(
    overrides: [
      statsStoreProvider.overrideWithValue(stats),
      savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
    ],
  );
  addTearDown(container.dispose);
  container.read(gameControllerProvider.notifier).resumeGame(
        GameSnapshot(
          state: end,
          config: config,
          humanPlayer: config.mode == GameMode.vsAi ? 0 : null,
          nextFirstPlayer: 1,
        ),
      );

  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        theme: gebetaTheme(),
        routes: {
          Routes.home: (_) => const Scaffold(body: Text('HOME')),
          Routes.game: (_) => const Scaffold(body: Text('GAME')),
        },
        home: const ResultScreen(),
      ),
    ),
  );
  await tester.pump();
  return (container, stats);
}

void main() {
  testWidgets('a win shows the final pits and is recorded', (tester) async {
    final (_, stats) = await openResult(tester, player0Wins);

    expect(find.text('You won!'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect((await stats.load()).count(Level.novice, Outcome.win), 1);
  });

  testWidgets('a loss shows the final pits and is recorded', (tester) async {
    final (_, stats) = await openResult(tester, player1Wins);

    expect(find.text('You lost'), findsOneWidget);
    expect(find.text('20'), findsOneWidget);
    expect(find.text('28'), findsOneWidget);
    expect((await stats.load()).count(Level.novice, Outcome.loss), 1);
  });

  testWidgets('a draw shows the final pits and is recorded', (tester) async {
    final (_, stats) = await openResult(tester, drawn);

    expect(find.text("It's a draw"), findsOneWidget);
    expect(find.text('24'), findsNWidgets(2));
    expect((await stats.load()).count(Level.novice, Outcome.draw), 1);
  });

  testWidgets('a two-player game names the winner', (tester) async {
    await openResult(tester, player1Wins, config: twoPlayers);

    expect(find.text('Player 2 wins!'), findsOneWidget);
    expect(find.text('Rematch'), findsOneWidget);
  });

  testWidgets('Play Again starts a new game with the same settings',
      (tester) async {
    final (container, _) = await openResult(tester, player0Wins);

    await tester.tap(find.text('Play Again'));
    await tester.pumpAndSettle();

    expect(find.text('GAME'), findsOneWidget);
    final state = container.read(gameControllerProvider);
    expect(state.config, vsNovice);
    expect(state.phase, Phase.awaitingInput);
    expect(state.game.holes, List<int>.filled(12, 4));
  });

  testWidgets('Home goes home', (tester) async {
    await openResult(tester, player0Wins);

    await tester.tap(find.text('Home'));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('seeds fall after a win', (tester) async {
    await openResult(tester, player0Wins, reducedMotion: false);

    expect(find.byKey(const ValueKey('falling-seeds')), findsOneWidget);
    await tester.pumpAndSettle(); // the seeds fall once and stop
  });

  testWidgets('no falling seeds with reduced motion', (tester) async {
    await openResult(tester, player0Wins);

    expect(find.byKey(const ValueKey('falling-seeds')), findsNothing);
  });

  testWidgets('no falling seeds after a loss', (tester) async {
    await openResult(tester, player1Wins, reducedMotion: false);

    expect(find.byKey(const ValueKey('falling-seeds')), findsNothing);
  });
}

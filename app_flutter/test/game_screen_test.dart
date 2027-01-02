// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/services/settings_store.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/state/settings_state.dart';
import 'package:gebeta/ui/board/board_view.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/result_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';
import 'package:gebeta/ai/levels.dart';

const twoPlayers = GameConfig(mode: GameMode.twoPlayers);
const vsNovice = GameConfig(
  mode: GameMode.vsAi,
  level: Level.novice,
  firstMove: FirstMove.human,
);

/// Pump frames for a while. The board may have endless animations, so this
/// does not wait for them to stop (pumpAndSettle would never finish).
Future<void> pumpFor(WidgetTester tester, int milliseconds) async {
  var elapsed = 0;
  while (elapsed < milliseconds) {
    await tester.pump(const Duration(milliseconds: 50));
    elapsed += 50;
  }
}

GameSnapshot snapshotOf(GameState state, GameConfig config, {int? human}) {
  return GameSnapshot(
    state: state,
    config: config,
    humanPlayer: human,
    nextFirstPlayer: 1,
  );
}

/// Opens the game screen on a landscape phone, then resumes the given game.
Future<ProviderContainer> openGame(
  WidgetTester tester,
  GameSnapshot snapshot,
) async {
  tester.view.physicalSize = const Size(1688, 780);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        settingsStoreProvider.overrideWithValue(FakeSettingsStore()),
      ],
      child: MaterialApp(
        theme: gebetaTheme(),
        routes: {
          Routes.home: (_) => const Scaffold(body: Center(child: Text('HOME'))),
          Routes.result: (_) => const ResultScreen(),
        },
        home: const GameScreen(),
      ),
    ),
  );
  final container =
      ProviderScope.containerOf(tester.element(find.byType(GameScreen)));
  container.read(gameControllerProvider.notifier).resumeGame(snapshot);
  await pumpFor(tester, 300);
  return container;
}

void main() {
  testWidgets('a two-player game shows the board, controls and pit totals',
      (tester) async {
    await openGame(tester, snapshotOf(newGame(), twoPlayers));

    expect(find.byType(BoardView), findsOneWidget);
    expect(find.text('Player 1'), findsOneWidget);
    expect(find.text('Player 2'), findsOneWidget);
    expect(find.text('Slow'), findsOneWidget);
    expect(find.text('Normal'), findsOneWidget);
    expect(find.text('Fast'), findsOneWidget);
    expect(find.text('Skip animation'), findsOneWidget);
    expect(find.byTooltip('Pause'), findsOneWidget);
    expect(find.byTooltip('Back'), findsOneWidget);
    expect(find.text('Player 1: tap a glowing hole'), findsOneWidget);
  });

  testWidgets('against the computer the pits are named You and Computer',
      (tester) async {
    await openGame(tester, snapshotOf(newGame(), vsNovice, human: 0));

    expect(find.text('You'), findsOneWidget);
    expect(find.text('Computer'), findsOneWidget);
    expect(find.text('Your turn: tap a glowing hole'), findsOneWidget);
  });

  testWidgets('the board is flipped while player 1 moves in a two-player game',
      (tester) async {
    await openGame(tester, snapshotOf(newGame(firstPlayer: 1), twoPlayers));

    final board = tester.widget<BoardView>(find.byType(BoardView));
    expect(board.flipForPlayerOne, true);
    expect(board.inputEnabled, true);
  });

  testWidgets('the speed buttons change and save the setting', (tester) async {
    final container = await openGame(tester, snapshotOf(newGame(), twoPlayers));

    await tester.tap(find.text('Fast'));
    await pumpFor(tester, 300);
    expect(container.read(settingsProvider).speed, AnimationSpeed.fast);
    expect(
      await container.read(settingsStoreProvider).animationSpeed(),
      AnimationSpeed.fast,
    );
    final board = tester.widget<BoardView>(find.byType(BoardView));
    expect(board.speed, AnimationSpeed.fast);
  });

  testWidgets('Back asks first. Keep playing stays, Leave abandons the game',
      (tester) async {
    final container = await openGame(tester, snapshotOf(newGame(), twoPlayers));

    await tester.tap(find.byTooltip('Back'));
    await pumpFor(tester, 400);
    expect(find.text('Leave this game?'), findsOneWidget);
    await tester.tap(find.text('Keep playing'));
    await pumpFor(tester, 400);
    expect(find.byType(GameScreen), findsOneWidget);
    expect(container.read(gameControllerProvider).phase, Phase.awaitingInput);

    await tester.tap(find.byTooltip('Back'));
    await pumpFor(tester, 400);
    await tester.tap(find.text('Leave'));
    await pumpFor(tester, 600);
    expect(container.read(gameControllerProvider).phase, Phase.idle);
    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('Pause stops input and Resume starts it again', (tester) async {
    final container = await openGame(tester, snapshotOf(newGame(), twoPlayers));

    await tester.tap(find.byTooltip('Pause'));
    await pumpFor(tester, 400);
    expect(find.text('Paused'), findsWidgets);
    expect(container.read(gameControllerProvider).paused, true);
    final pausedBoard = tester.widget<BoardView>(find.byType(BoardView));
    expect(pausedBoard.inputEnabled, false);

    await tester.tap(find.text('Resume'));
    await pumpFor(tester, 400);
    expect(container.read(gameControllerProvider).paused, false);
    final board = tester.widget<BoardView>(find.byType(BoardView));
    expect(board.inputEnabled, true);
  });

  testWidgets('a full game can be played, and it ends on the result screen',
      (tester) async {
    // Player 0 plays hole 3. The seed lands in the empty hole 4 and captures
    // the 3 seeds in hole 7, so player 1 has nothing left and the game is over.
    final nearEnd = GameState(
      holes: const [0, 0, 0, 1, 0, 0, 0, 3, 0, 0, 0, 0],
      pits: const [10, 10],
      player: 0,
    );
    final container =
        await openGame(tester, snapshotOf(nearEnd, vsNovice, human: 0));

    container.read(gameControllerProvider.notifier).onHoleTapped(3);
    await pumpFor(
        tester, 6000); // the board plays the move, then the result opens

    final state = container.read(gameControllerProvider);
    expect(state.phase, Phase.gameOver);
    expect(state.result, 0);
    expect(find.byType(ResultScreen), findsOneWidget);
  });
}

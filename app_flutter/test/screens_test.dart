// U2-12: one widget test per screen. Each test builds the screen, checks that
// the tap targets are large enough, and uses the main button.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/app.dart' show gebetaTheme;
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/state/game_controller.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/home_screen.dart';
import 'package:gebeta/ui/screens/how_to_play_screen.dart';
import 'package:gebeta/ui/screens/opponent_select_screen.dart';
import 'package:gebeta/ui/screens/result_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';
import 'package:gebeta/ui/screens/settings_screen.dart';
import 'package:gebeta/ui/screens/splash_screen.dart';

/// A pretend controller. It only writes down what the screen asked for.
class SpyController extends GameController {
  SpyController(this.initialState);

  final GameUiState initialState;
  final List<String> calls = [];
  GameConfig? startedWith;

  @override
  GameUiState build() => initialState;

  @override
  void startGame(GameConfig config) {
    startedWith = config;
    calls.add('startGame');
  }

  @override
  void restartGame() => calls.add('restartGame');

  @override
  void setPaused(bool paused) => calls.add('setPaused $paused');
}

/// A game in progress between two players.
GameUiState playing() => GameUiState(
      game: GameState(
        holes: List<int>.filled(12, 4),
        pits: const [0, 0],
        player: 0,
      ),
      phase: Phase.awaitingInput,
      config: const GameConfig(mode: GameMode.twoPlayers),
    );

/// A game against Novice that the player has won.
GameUiState won() => GameUiState(
      game: GameState(
        holes: List<int>.filled(12, 0),
        pits: const [28, 20],
        player: 1,
      ),
      phase: Phase.gameOver,
      config: const GameConfig(mode: GameMode.vsAi, level: Level.novice),
      humanPlayer: 0,
      result: 0,
      finalPits: const [28, 20],
    );

/// Shows one screen on a landscape phone, with fake providers.
Future<SpyController> openScreen(
  WidgetTester tester,
  Widget screen, {
  GameUiState? state,
  FakeSettingsStore? settings,
}) async {
  tester.view.physicalSize = const Size(1688, 780);
  tester.view.devicePixelRatio = 2.0;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.accessibilityFeaturesTestValue =
      const FakeAccessibilityFeatures(disableAnimations: true);
  addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);

  final spy = SpyController(state ?? GameUiState.initial());
  Widget stub(String name) => Scaffold(body: Text(name));

  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        gameControllerProvider.overrideWith(() => spy),
        statsStoreProvider.overrideWithValue(FakeStatsStore()),
        savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
        settingsStoreProvider.overrideWithValue(
          settings ?? FakeSettingsStore(),
        ),
      ],
      child: MaterialApp(
        theme: gebetaTheme(),
        routes: {
          Routes.home: (_) => stub('HOME'),
          Routes.opponent: (_) => stub('OPPONENT'),
          Routes.game: (_) => stub('GAME'),
          Routes.howToPlay: (_) => stub('HOW TO PLAY'),
          Routes.settings: (_) => stub('SETTINGS'),
        },
        home: screen,
      ),
    ),
  );
  return spy;
}

/// Everything that can be tapped must be at least 48 x 48.
Future<void> expectBigTapTargets(WidgetTester tester) async {
  final semantics = tester.ensureSemantics();
  await tester.pumpAndSettle();
  await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
  semantics.dispose();
}

void main() {
  testWidgets('Splash builds, then opens Home', (tester) async {
    await openScreen(tester, const SplashScreen());
    expect(find.text('Gebeta'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 1600));
    await tester.pumpAndSettle();

    expect(find.text('HOME'), findsOneWidget);
  });

  testWidgets('Home: Play with a Friend starts a game', (tester) async {
    final spy = await openScreen(tester, const HomeScreen());
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Play with a Friend'));
    await tester.pumpAndSettle();

    expect(spy.startedWith?.mode, GameMode.twoPlayers);
    expect(find.text('GAME'), findsOneWidget);
  });

  testWidgets('Opponent select: Play Now starts a game', (tester) async {
    final spy = await openScreen(tester, const OpponentSelectScreen());
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Play Now'));
    await tester.pumpAndSettle();

    expect(spy.startedWith?.mode, GameMode.vsAi);
    expect(spy.startedWith?.level, Level.amateur);
  });

  testWidgets('Game: Pause pauses the controller', (tester) async {
    final spy = await openScreen(tester, const GameScreen(), state: playing());
    await expectBigTapTargets(tester);

    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();

    expect(spy.calls, ['setPaused true']);
  });

  testWidgets('Pause menu: Restart restarts the game', (tester) async {
    final spy = await openScreen(tester, const GameScreen(), state: playing());
    await tester.tap(find.byTooltip('Pause'));
    await tester.pumpAndSettle();
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Restart'));
    await tester.pumpAndSettle();

    expect(spy.calls, ['setPaused true', 'restartGame', 'setPaused false']);
  });

  testWidgets('Result: Play Again starts a game', (tester) async {
    final spy = await openScreen(tester, const ResultScreen(), state: won());
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Play Again'));
    await tester.pumpAndSettle();

    expect(spy.startedWith?.level, Level.novice);
    expect(find.text('GAME'), findsOneWidget);
  });

  testWidgets('How to Play: Next shows the next lesson', (tester) async {
    await openScreen(tester, const HowToPlayScreen());
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Lesson 2 of 5'), findsOneWidget);
  });

  testWidgets('Settings: the Music switch is saved', (tester) async {
    final store = FakeSettingsStore();
    await openScreen(tester, const SettingsScreen(), settings: store);
    await expectBigTapTargets(tester);

    await tester.tap(find.text('Music'));
    await tester.pumpAndSettle();

    expect(await store.musicEnabled(), true);
  });
}

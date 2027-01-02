// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/engine.dart';
import 'package:gebeta/services/saved_game_store.dart';
import 'package:gebeta/state/fakes.dart';
import 'package:gebeta/state/game_ui_state.dart';
import 'package:gebeta/state/providers.dart';
import 'package:gebeta/ui/screens/game_screen.dart';
import 'package:gebeta/ui/screens/routes.dart';

void main() {
  testWidgets('resuming a finished game opens the result screen',
      (tester) async {
    tester.view.physicalSize = const Size(1600, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    final container = ProviderContainer(
      overrides: [
        savedGameStoreProvider.overrideWithValue(FakeSavedGameStore()),
        statsStoreProvider.overrideWithValue(FakeStatsStore()),
      ],
    );
    addTearDown(container.dispose);

    // Player 1 has no seeds to move, so the game is already over.
    container.read(gameControllerProvider.notifier).resumeGame(
          GameSnapshot(
            state: GameState(
              holes: const [0, 0, 0, 0, 2, 2, 0, 0, 0, 0, 0, 0],
              pits: const [24, 20],
              player: 1,
            ),
            config: const GameConfig(mode: GameMode.twoPlayers),
            humanPlayer: null,
            nextFirstPlayer: 1,
          ),
        );

    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: MaterialApp(
          home: const GameScreen(),
          routes: {Routes.result: (_) => const Text('result reached')},
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));

    expect(find.text('result reached'), findsOneWidget);
  });
}

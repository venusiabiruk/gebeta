import 'package:flame/game.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/ui/board/board_game.dart';

final example3 = GameState(
  holes: [0, 0, 0, 1, 0, 2, 3, 2, 5, 0, 0, 4],
  pits: [0, 0],
  player: 0,
);
const example3Events = <GameEvent>[
  LiftEvent(3, 1),
  SowEvent(4),
  CaptureEvent(7, 2),
  TurnEndEvent(TurnEndReason.captured),
];
const example3AfterHoles = [0, 0, 0, 0, 1, 2, 3, 0, 5, 0, 0, 4];

Future<void> pumpBoard(WidgetTester tester, BoardGame game) async {
  await tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 800,
            height: 300,
            child: GameWidget(game: game),
          ),
        ),
      ),
    ),
  );
  for (var i = 0; i < 40 && !game.isReady; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

List<int> counts(BoardGame game) => [
      for (final hole in game.holeComponents) hole.count,
    ];

void main() {
  testWidgets('going to the background pauses the board, coming back resumes',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    expect(game.paused, false);

    game.lifecycleStateChange(AppLifecycleState.paused);
    expect(game.paused, true);

    game.lifecycleStateChange(AppLifecycleState.resumed);
    expect(game.paused, false);
  });

  testWidgets('inactive (for example a pulled-down status bar) does not pause',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.lifecycleStateChange(AppLifecycleState.inactive);
    expect(game.paused, false);
  });

  testWidgets('a turn in progress finishes correctly after a background cycle',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var done = 0;
    game.playTurn(from: example3, events: example3Events, onDone: () => done++);
    game.update(0.1); // part way through the turn
    final before = counts(game);

    game.lifecycleStateChange(AppLifecycleState.paused);
    await tester.pump(const Duration(seconds: 10)); // time passes in background
    expect(game.paused, true);
    expect(game.isPlaying, true, reason: 'the turn is still waiting');
    expect(done, 0);
    expect(counts(game), before, reason: 'nothing moved in the background');

    game.lifecycleStateChange(AppLifecycleState.resumed);
    game.update(100); // let the rest of the turn play
    expect(done, 1, reason: 'finished once, not twice');
    expect(game.isPlaying, false);
    expect(counts(game), example3AfterHoles);
  });

  testWidgets('an idle board stops the game loop, so pumpAndSettle finishes',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.showPosition(holes: example3.holes, pits: [0, 0]);
    await tester.pumpAndSettle();
    expect(game.isIdle, true);
    expect(game.isIdlePaused, true);
  });

  testWidgets('a board with a glowing hole keeps running', (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.showPosition(holes: example3.holes, pits: [0, 0], tappable: {3, 5});
    for (var i = 0; i < 10; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(game.isIdle, false);
    expect(game.paused, false);
  });

  testWidgets('a new turn wakes an idle board and it goes idle again',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.showPosition(holes: example3.holes, pits: [0, 0]);
    await tester.pumpAndSettle();
    expect(game.isIdlePaused, true);

    var done = 0;
    game.playTurn(from: example3, events: example3Events, onDone: () => done++);
    expect(game.isIdlePaused, false);
    expect(game.paused, false);

    await tester.pumpAndSettle(); // the real game loop plays the turn
    expect(done, 1);
    expect(counts(game), example3AfterHoles);
    expect(game.isIdlePaused, true);
  });

  testWidgets('an idle board does not wake up while in the background',
      (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.showPosition(holes: example3.holes, pits: [0, 0]);
    await tester.pumpAndSettle();
    expect(game.isIdlePaused, true);

    game.lifecycleStateChange(AppLifecycleState.paused);
    game.showPosition(holes: example3.holes, pits: [0, 0], tappable: {3});
    expect(game.paused, true, reason: 'still stopped in the background');

    game.lifecycleStateChange(AppLifecycleState.resumed);
    expect(game.paused, false);
  });

  testWidgets(
      'with pulseGlow off, a board waiting for a tap lets '
      'pumpAndSettle finish', (tester) async {
    final game = BoardGame()..pulseGlow = false;
    await pumpBoard(tester, game);
    game.showPosition(holes: example3.holes, pits: [0, 0], tappable: {3, 5});
    await tester.pumpAndSettle();
    expect(game.isIdlePaused, true);
  });
}

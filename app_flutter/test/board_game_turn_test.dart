import 'package:flame/game.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/ui/board/board_game.dart';

// Spec example 3: player 0 plays hole 3, lands in empty hole 4 and captures the
// 2 seeds of the opposite hole 7.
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

/// Shows [game] in an 800 x 300 box and waits until it has loaded.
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
  // The tests move the game forward by hand with game.update(seconds), so they
  // do not depend on the real clock.

  testWidgets('plays a turn to the end: final position and landing ring', (
    tester,
  ) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var done = 0;
    game.playTurn(from: example3, events: example3Events, onDone: () => done++);
    expect(game.isPlaying, true);
    expect(counts(game), example3.holes, reason: 'the first frame');

    game.update(100);
    expect(done, 1);
    expect(game.isPlaying, false);
    expect(counts(game), example3AfterHoles);
    expect(game.pitComponents[0].count, 2);
    expect(game.pitComponents[1].count, 0);
    expect(game.landing, 4);
    expect(game.holeComponents[4].landing, true);
    expect(game.holeComponents.where((h) => h.tappable), isEmpty);
    expect(game.flyingSeedCount, 0);
    expect(game.handComponent.visible, false);
  });

  testWidgets('announces every event once, in order', (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    final started = <GameEvent>[];
    game.playTurn(
      from: example3,
      events: example3Events,
      onEventStarted: started.add,
    );
    expect(started, [example3Events[0]], reason: 'the first one at once');
    game.update(100);
    expect(started, example3Events);
  });

  testWidgets('the lifted hole pulses its ring while it is lifted', (
    tester,
  ) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.playTurn(from: example3, events: example3Events);
    game.update(0.1);
    expect(game.holeComponents[3].tappable, true);
    expect(game.holeComponents.where((h) => h.tappable).length, 1);
    game.update(0.2); // the sow has begun
    expect(game.holeComponents[3].tappable, false);
  });

  testWidgets('a sown seed flies between the holes, with the hand count', (
    tester,
  ) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.playTurn(from: example3, events: example3Events);
    game.update(0.2 + 0.11); // halfway through the sow of hole 3 to hole 4

    expect(game.flyingSeedCount, 1);
    final seed = game.seedComponents.firstWhere((s) => s.visible);
    final from = game.holeComponents[3].position;
    final to = game.holeComponents[4].position;
    expect(seed.position.x > from.x && seed.position.x < to.x, true);
    expect(seed.position.y < from.y, true, reason: 'it flies in an arc');
    expect(counts(game)[3], 0);
    expect(counts(game)[4], 0, reason: 'it has not landed yet');

    expect(game.handComponent.visible, true);
    expect(game.handComponent.count, 1);
    expect(game.handComponent.position.y < seed.position.y, true);
  });

  testWidgets('a capture empties the hole into the pit', (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    game.playTurn(from: example3, events: example3Events);
    game.update(0.2 + 0.22 + 0.3); // two thirds of the capture

    expect(game.holeComponents[7].count, 1);
    expect(game.pitComponents[0].count, 1);
    expect(game.flyingSeedCount, 1);
    final seed = game.seedComponents.firstWhere((s) => s.visible);
    expect(
      seed.position.x > game.holeComponents[7].position.x,
      true,
      reason: 'on its way to pit 0, on the right',
    );
    expect(game.handComponent.visible, false);
  });

  testWidgets('skipTurn jumps to the final position and finishes once', (
    tester,
  ) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var done = 0;
    game.playTurn(from: example3, events: example3Events, onDone: () => done++);
    game.update(0.1);
    game.skipTurn();
    expect(done, 1);
    expect(game.isPlaying, false);
    expect(counts(game), example3AfterHoles);
    expect(game.pitComponents[0].count, 2);
    expect(game.flyingSeedCount, 0);
    game.skipTurn(); // nothing is playing: no second call
    game.update(1);
    expect(done, 1);
  });

  testWidgets('the speed setting changes how long a turn takes', (
    tester,
  ) async {
    final fast = BoardGame();
    await pumpBoard(tester, fast);
    fast.playTurn(from: example3, events: example3Events, durationScale: 0.5);
    fast.update(0.5); // the turn takes 0.87 s at normal speed, 0.435 s here
    expect(fast.isPlaying, false);

    final normal = BoardGame();
    await pumpBoard(tester, normal);
    normal.playTurn(from: example3, events: example3Events);
    normal.update(0.5);
    expect(normal.isPlaying, true);
  });

  testWidgets('an event that cannot happen reports an error, not a result', (
    tester,
  ) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var done = 0;
    Object? error;
    game.playTurn(
      from: example3,
      events: const [SowEvent(4)], // a sow with an empty hand
      onDone: () => done++,
      onError: (e) => error = e,
    );
    game.update(1);
    expect(error, isA<StateError>());
    expect(done, 0);
    expect(game.isPlaying, false);
    expect(game.flyingSeedCount, 0);
  });

  testWidgets('showPosition replaces a turn in progress', (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var done = 0;
    game.playTurn(from: example3, events: example3Events, onDone: () => done++);
    game.update(0.3);
    game.showPosition(holes: List<int>.filled(12, 4), pits: const [0, 0]);
    expect(game.isPlaying, false);
    expect(counts(game), List<int>.filled(12, 4));
    expect(game.flyingSeedCount, 0);
    expect(game.handComponent.visible, false);
    game.update(100);
    expect(done, 0, reason: 'the dropped turn never finishes');
  });

  testWidgets('a new turn replaces the one that is playing', (tester) async {
    final game = BoardGame();
    await pumpBoard(tester, game);
    var first = 0;
    var second = 0;
    game.playTurn(
      from: example3,
      events: example3Events,
      onDone: () => first++,
    );
    game.update(0.3);
    game.playTurn(
      from: example3,
      events: example3Events,
      onDone: () => second++,
    );
    expect(counts(game), example3.holes, reason: 'back to the first frame');
    game.update(100);
    expect(first, 0);
    expect(second, 1);
  });

  testWidgets(
    'a turn asked for before the game has loaded starts when it has',
    (tester) async {
      final game = BoardGame();
      final started = <GameEvent>[];
      game.playTurn(
        from: example3,
        events: example3Events,
        onEventStarted: started.add,
      );
      expect(game.isPlaying, false);
      await pumpBoard(tester, game);
      expect(game.isPlaying, true);
      expect(started, [example3Events[0]]);
    },
  );

  testWidgets('flipped, the seed flies where the flipped holes are', (
    tester,
  ) async {
    final game = BoardGame(flip: true);
    await pumpBoard(tester, game);
    game.playTurn(from: example3, events: example3Events);
    game.update(0.2 + 0.11);
    final seed = game.seedComponents.firstWhere((s) => s.visible);
    final from = game.holeComponents[3].position;
    final to = game.holeComponents[4].position;
    // Flipped, hole 4 is to the left of hole 3.
    expect(to.x < from.x, true);
    expect(seed.position.x < from.x && seed.position.x > to.x, true);
  });
}

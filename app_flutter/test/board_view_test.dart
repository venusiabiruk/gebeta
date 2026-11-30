import 'package:flame/game.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/turn.dart';
import 'package:gebeta/ui/board/board_game.dart';
import 'package:gebeta/ui/board/board_view.dart';
import 'package:gebeta/ui/board/layout.dart';
import 'package:gebeta/ui/board/static_board.dart';

// Spec example 3: player 0 plays hole 3, lands in empty hole 4 and captures the
// 2 seeds of the opposite hole 7. Player 0's legal moves are holes 3 and 5.
final example3 = GameState(
  holes: [0, 0, 0, 1, 0, 2, 3, 2, 5, 0, 0, 4],
  pits: [0, 0],
  player: 0,
);
const example3AfterHoles = [0, 0, 0, 0, 1, 2, 3, 0, 5, 0, 0, 4];
final example3Events = applyMove(example3, 3).events;
final example3After = applyMove(example3, 3).state;

final startPosition = GameState(
  holes: List<int>.filled(12, 4),
  pits: [0, 0],
  player: 0,
);

// ------------------------------------------------------------------ helpers

Widget boxed(Widget child, {bool reduced = false}) {
  Widget content = Scaffold(
    body: Center(child: SizedBox(width: 800, height: 300, child: child)),
  );
  if (reduced) {
    content = MediaQuery(
      data: const MediaQueryData(size: Size(800, 400), disableAnimations: true),
      child: content,
    );
  }
  return MaterialApp(home: content);
}

Finder gameFinder() => find.byType(GameWidget<BoardGame>);

BoardGame gameOf(WidgetTester tester) =>
    tester.widget<GameWidget<BoardGame>>(gameFinder()).game!;

/// Waits until the Flame game has created its components.
Future<BoardGame> loaded(WidgetTester tester) async {
  for (var i = 0; i < 40 && !gameOf(tester).isReady; i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  return gameOf(tester);
}

/// A BoardView alone, with its callbacks recorded.
Future<BoardGame> pumpView(
  WidgetTester tester, {
  GameState? state,
  bool inputEnabled = true,
  bool flip = false,
  List<GameEvent>? events,
  GameState? expectedAfter,
  void Function()? onEventsDone,
  void Function(GameEvent)? onEventStarted,
  void Function(int)? onHoleTap,
}) async {
  await tester.pumpWidget(
    boxed(
      BoardView(
        state: state ?? example3,
        inputEnabled: inputEnabled,
        flipForPlayerOne: flip,
        events: events,
        expectedAfter: expectedAfter,
        onEventsDone: onEventsDone,
        onEventStarted: onEventStarted,
        onHoleTap: onHoleTap ?? (_) {},
      ),
    ),
  );
  return loaded(tester);
}

Future<void> tapAt(WidgetTester tester, Finder board, Offset inside) async {
  await tester.tapAt(tester.getTopLeft(board) + inside);
}

Future<void> tapHole(
  WidgetTester tester,
  int hole, {
  bool flip = false,
  Finder? board,
}) async {
  final finder = board ?? gameFinder();
  final size = tester.getSize(finder);
  await tapAt(tester, finder, holeCenter(hole, size, flip: flip));
}

List<int> counts(BoardGame game) => [
      for (final hole in game.holeComponents) hole.count,
    ];

Set<int> ringed(BoardGame game) => {
      for (final hole in game.holeComponents)
        if (hole.tappable) hole.hole,
    };

/// A stand-in for Person 2's GameController, with the same flow: a tap asks the
/// engine for the events and the position after them; when the board says it is
/// done, the position becomes the position after the turn.
class Harness extends StatefulWidget {
  const Harness({
    super.key,
    required this.start,
    this.inputEnabled = true,
    this.flip = false,
    this.reduced = false,
  });

  final GameState start;
  final bool inputEnabled;
  final bool flip;
  final bool reduced;

  @override
  State<Harness> createState() => HarnessState();
}

class HarnessState extends State<Harness> {
  late GameState game = widget.start;
  List<GameEvent>? events;
  GameState? after;
  final taps = <int>[];
  final started = <GameEvent>[];
  int done = 0;

  void tap(int hole) {
    taps.add(hole);
    final result = applyMove(game, hole);
    setState(() {
      events = result.events;
      after = result.state;
    });
  }

  void eventsDone() {
    done++;
    setState(() {
      game = after!;
      events = null;
      after = null;
    });
  }

  void show(GameState state) => setState(() => game = state);

  @override
  Widget build(BuildContext context) => boxed(
        BoardView(
          state: game,
          inputEnabled: widget.inputEnabled,
          onHoleTap: tap,
          events: events,
          expectedAfter: after,
          onEventsDone: eventsDone,
          onEventStarted: started.add,
          flipForPlayerOne: widget.flip,
        ),
        reduced: widget.reduced,
      );
}

HarnessState harness(WidgetTester tester) =>
    tester.state<HarnessState>(find.byType(Harness));

void main() {
  group('at rest', () {
    testWidgets('shows the position and rings only the legal holes', (
      tester,
    ) async {
      final game = await pumpView(tester);
      expect(counts(game), example3.holes);
      expect(game.pitComponents.map((p) => p.count), [0, 0]);
      expect(ringed(game), {3, 5});
    });

    testWidgets('inputEnabled false: no rings and no taps', (tester) async {
      final taps = <int>[];
      final game = await pumpView(
        tester,
        inputEnabled: false,
        onHoleTap: taps.add,
      );
      expect(ringed(game), isEmpty);
      await tapHole(tester, 3);
      expect(taps, isEmpty);
    });

    testWidgets('a tap on a legal hole calls onHoleTap with its number', (
      tester,
    ) async {
      final taps = <int>[];
      await pumpView(tester, onHoleTap: taps.add);
      await tapHole(tester, 3);
      await tapHole(tester, 5);
      expect(taps, [3, 5]);
    });

    testWidgets(
      'taps on an empty hole, the other side or the wood do nothing',
      (tester) async {
        final taps = <int>[];
        await pumpView(tester, onHoleTap: taps.add);
        await tapHole(tester, 0); // empty
        await tapHole(tester, 4); // empty
        await tapHole(tester, 8); // the opponent's hole, with seeds
        await tapAt(tester, gameFinder(), const Offset(3, 3)); // a corner
        expect(taps, isEmpty);
      },
    );

    testWidgets('the touch area is a little wider than the hole', (
      tester,
    ) async {
      final taps = <int>[];
      await pumpView(tester, onHoleTap: taps.add);
      final size = tester.getSize(gameFinder());
      final center = holeCenter(3, size);
      final radius = holeRadius(size);
      await tapAt(tester, gameFinder(), center + Offset(radius * 1.1, 0));
      expect(taps, [3], reason: 'just outside the hole');
      await tapAt(tester, gameFinder(), center + Offset(0, radius * 1.4));
      expect(taps, [3], reason: 'well outside it, on the wood');
    });

    testWidgets('the board keeps its shape and is centered', (tester) async {
      await pumpView(tester);
      final size = tester.getSize(gameFinder());
      expect(size.width / size.height, closeTo(boardAspect, 0.01));
      final center = tester.getCenter(gameFinder());
      expect(center.dx, closeTo(400, 1)); // the box is 800 wide, centered
    });

    testWidgets('a new position with no events jumps to it, no animation', (
      tester,
    ) async {
      await tester.pumpWidget(Harness(start: startPosition));
      final game = await loaded(tester);
      expect(counts(game), startPosition.holes);
      harness(tester).show(example3);
      await tester.pump();
      expect(counts(game), example3.holes);
      expect(ringed(game), {3, 5});
      expect(harness(tester).started, isEmpty);
      expect(harness(tester).done, 0);
      expect(game.isPlaying, false);
    });
  });

  group('a turn with the fake controller (the M2 check)', () {
    testWidgets('tap, animation, onEventsDone, then the position after', (
      tester,
    ) async {
      await tester.pumpWidget(Harness(start: example3));
      final game = await loaded(tester);
      final h = harness(tester);

      await tapHole(tester, 3);
      await tester.pump();
      expect(h.taps, [3]);
      expect(game.isPlaying, true);
      expect(counts(game), example3.holes, reason: 'the first frame');
      expect(ringed(game), {3}, reason: 'only the lifted hole has its ring');

      game.update(100); // the whole turn
      await tester.pump();
      expect(h.done, 1);
      expect(h.game, example3After);
      expect(h.events, null);
      expect(h.started, example3Events, reason: 'every event was announced');
      expect(counts(game), example3AfterHoles);
      expect(game.pitComponents[0].count, 2);
      expect(game.holeComponents[4].landing, true, reason: 'the landing ring');
      expect(ringed(game), {6, 8, 11}, reason: 'player 1 is to move');
    });

    testWidgets('a tap during the turn skips it and plays no move', (
      tester,
    ) async {
      await tester.pumpWidget(Harness(start: example3));
      final game = await loaded(tester);
      final h = harness(tester);

      await tapHole(tester, 3);
      await tester.pump();
      game.update(0.1); // in the middle of the lift
      expect(h.done, 0);

      await tapHole(tester, 5); // a legal hole, but a turn is playing
      await tester.pump();
      expect(h.taps, [3], reason: 'the second tap was not a move');
      expect(h.done, 1, reason: 'it skipped to the end');
      expect(h.game, example3After);
      expect(counts(game), example3AfterHoles);
    });

    testWidgets('the landing ring goes away when another position is shown', (
      tester,
    ) async {
      await tester.pumpWidget(Harness(start: example3));
      final game = await loaded(tester);
      await tapHole(tester, 3);
      await tester.pump();
      game.update(100);
      await tester.pump();
      expect(game.holeComponents[4].landing, true);

      harness(tester).show(startPosition);
      await tester.pump();
      expect(game.holeComponents.where((h) => h.landing), isEmpty);
    });
  });

  group('never misleading the player', () {
    // The test framework checks that debugPrint is back to normal when the test
    // body ends, before any tear-down callback runs, so it is restored in a
    // finally block.
    testWidgets(
      'a board that ends differently from expectedAfter snaps to it',
      (tester) async {
        final logs = <String>[];
        final saved = debugPrint;
        debugPrint =
            (String? message, {int? wrapWidth}) => logs.add(message ?? '');
        try {
          var done = 0;
          final wrong = GameState(
            holes: List<int>.filled(12, 4),
            pits: [0, 0],
            player: 1,
          );
          final game = await pumpView(
            tester,
            events: example3Events,
            expectedAfter: wrong,
            onEventsDone: () => done++,
          );
          game.update(100);
          await tester.pump();
          expect(done, 1, reason: 'the parent is told even so');
          expect(counts(game), wrong.holes, reason: 'it shows expectedAfter');
          expect(logs.any((m) => m.contains('expectedAfter')), true);
        } finally {
          debugPrint = saved;
        }
      },
    );

    testWidgets('events that cannot be played still end with onEventsDone', (
      tester,
    ) async {
      final saved = debugPrint;
      debugPrint = (String? message, {int? wrapWidth}) {};
      try {
        var done = 0;
        final game = await pumpView(
          tester,
          events: const [SowEvent(4)], // a sow with an empty hand
          expectedAfter: example3After,
          onEventsDone: () => done++,
        );
        game.update(1);
        await tester.pump();
        expect(done, 1);
        expect(counts(game), example3AfterHoles, reason: 'the true position');
      } finally {
        debugPrint = saved;
      }
    });
  });
  group('flipForPlayerOne', () {
    testWidgets('the board is rotated and taps follow the rotation', (
      tester,
    ) async {
      final taps = <int>[];
      final player1 = startPosition.copyWith(player: 1);
      final game = await pumpView(
        tester,
        state: player1,
        flip: true,
        onHoleTap: taps.add,
      );
      final size = tester.getSize(gameFinder());
      for (var h = 0; h < 12; h++) {
        final c = holeCenter(h, size, flip: true);
        expect(game.holeComponents[h].position.x, closeTo(c.dx, 0.01));
        expect(game.holeComponents[h].position.y, closeTo(c.dy, 0.01));
      }
      expect(ringed(game), {6, 7, 8, 9, 10, 11});
      await tapHole(tester, 6, flip: true);
      expect(taps, [6]);
    });
  });

  group('reduced motion', () {
    testWidgets('draws a static board: no game loop, the screen can settle', (
      tester,
    ) async {
      await tester.pumpWidget(
        boxed(
          BoardView(state: example3, inputEnabled: true, onHoleTap: (_) {}),
          reduced: true,
        ),
      );
      await tester.pumpAndSettle(); // would time out with a running game
      expect(gameFinder(), findsNothing);
      final painter = tester
          .widget<CustomPaint>(
            find.byKey(const ValueKey('static-board')),
          )
          .painter! as StaticBoardPainter;
      expect(painter.holes, example3.holes);
      expect(painter.tappable, {3, 5});
    });

    testWidgets('a turn is applied at once, then onEventsDone', (tester) async {
      await tester.pumpWidget(Harness(start: example3, reduced: true));
      await tester.pumpAndSettle();
      final board = find.byKey(const ValueKey('static-board'));
      await tapHole(tester, 3, board: board);
      await tester.pumpAndSettle();

      final h = harness(tester);
      expect(h.done, 1);
      expect(h.game, example3After);
      expect(h.started, isEmpty, reason: 'nothing is announced');
      final painter =
          tester.widget<CustomPaint>(board).painter! as StaticBoardPainter;
      expect(painter.holes, example3AfterHoles);
      expect(painter.pits, [2, 0]);
      expect(painter.landing, 4);
      expect(painter.tappable, {6, 8, 11});
    });
  });
}

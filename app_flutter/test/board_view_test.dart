// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/turn.dart';
import 'package:gebeta/services/settings_store.dart';
import 'package:gebeta/ui/board/board_view.dart';

GameState startState({int player = 0}) =>
    GameState(holes: List<int>.filled(12, 4), pits: [0, 0], player: player);

Widget app(Widget board) => MaterialApp(home: Scaffold(body: board));

// Only the holes the player may tap have a key (an invisible tap area).
Finder hole(int i) => find.byKey(ValueKey('hole-$i'));

/// Pumps until [done] is true (the Flame board needs a few frames to load and
/// then plays in real time).
Future<void> pumpUntil(WidgetTester tester, bool Function() done) async {
  for (var i = 0; i < 200 && !done(); i++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
}

void main() {
  testWidgets(
      'only the legal holes can be tapped, and they report their number',
      (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(
      app(
        BoardView(
          state: startState(),
          inputEnabled: true,
          onHoleTap: tapped.add,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(hole(3), findsOneWidget);
    expect(hole(8), findsNothing); // the other side
    await tester.tap(hole(3));
    expect(tapped, [3]);
  });

  testWidgets('player 1 can tap holes 6 to 11', (tester) async {
    final tapped = <int>[];
    await tester.pumpWidget(
      app(
        BoardView(
          state: startState(player: 1),
          inputEnabled: true,
          onHoleTap: tapped.add,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(hole(2), findsNothing);
    await tester.tap(hole(9));
    expect(tapped, [9]);
  });

  testWidgets('nothing can be tapped when inputEnabled is false', (
    tester,
  ) async {
    await tester.pumpWidget(
      app(
        BoardView(
          state: startState(),
          inputEnabled: false,
          onHoleTap: (_) {},
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    for (var i = 0; i < 12; i++) {
      expect(hole(i), findsNothing);
    }
  });

  testWidgets('an empty hole cannot be tapped', (tester) async {
    final state = GameState(
      holes: [0, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4],
      pits: [0, 0],
      player: 0,
    );
    await tester.pumpWidget(
      app(BoardView(state: state, inputEnabled: true, onHoleTap: (_) {})),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(hole(0), findsNothing);
    expect(hole(1), findsOneWidget);
  });

  testWidgets('events: onEventStarted for each, then onEventsDone once', (
    tester,
  ) async {
    final before = startState();
    final result = applyMove(before, 3);
    final started = <GameEvent>[];
    var done = 0;
    await tester.pumpWidget(
      app(
        BoardView(
          state: before,
          inputEnabled: true,
          onHoleTap: (_) {},
          events: result.events,
          expectedAfter: result.state,
          onEventStarted: started.add,
          onEventsDone: () => done++,
        ),
      ),
    );
    await pumpUntil(tester, () => done > 0);
    expect(started, result.events);
    expect(done, 1);
    // While events play, nothing is tappable whatever inputEnabled says.
    expect(hole(3), findsNothing);
  });

  testWidgets('a tap on the board while a turn plays skips to its end', (
    tester,
  ) async {
    final before = startState();
    final result = applyMove(before, 3);
    var done = 0;
    await tester.pumpWidget(
      app(
        BoardView(
          state: before,
          inputEnabled: true,
          onHoleTap: (_) {},
          events: result.events,
          expectedAfter: result.state,
          speed: AnimationSpeed.slow,
          onEventsDone: () => done++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, 0);
    await tester.tapAt(tester.getCenter(find.byType(BoardView)));
    await tester.pump();
    await tester.pump();
    expect(done, 1);
  });

  testWidgets('the controller skip finishes the turn', (tester) async {
    final controller = BoardViewController();
    final before = startState();
    final result = applyMove(before, 3);
    var done = 0;
    await tester.pumpWidget(
      app(
        BoardView(
          state: before,
          inputEnabled: true,
          onHoleTap: (_) {},
          events: result.events,
          expectedAfter: result.state,
          speed: AnimationSpeed.slow,
          controller: controller,
          onEventsDone: () => done++,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));
    controller.skip();
    await tester.pump();
    await tester.pump();
    expect(done, 1);
  });

  testWidgets('a wrong expectedAfter still ends the turn without a crash', (
    tester,
  ) async {
    final before = startState();
    final result = applyMove(before, 3);
    var done = 0;
    await tester.pumpWidget(
      app(
        BoardView(
          state: before,
          inputEnabled: true,
          onHoleTap: (_) {},
          events: result.events,
          expectedAfter: startState(), // not what the events produce
          onEventsDone: () => done++,
        ),
      ),
    );
    await pumpUntil(tester, () => done > 0);
    expect(done, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a state change with no events does not call onEventsDone', (
    tester,
  ) async {
    var done = 0;
    Widget board(GameState s) => app(
          BoardView(
            state: s,
            inputEnabled: false,
            onHoleTap: (_) {},
            onEventsDone: () => done++,
          ),
        );
    await tester.pumpWidget(board(startState()));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.pumpWidget(board(startState(player: 1)));
    await tester.pump(const Duration(milliseconds: 100));
    expect(done, 0);
  });

  testWidgets('flipForPlayerOne puts player 1 at the bottom', (tester) async {
    Future<void> pump({required int player, required bool flip}) async {
      await tester.pumpWidget(
        app(
          BoardView(
            state: startState(player: player),
            inputEnabled: true,
            onHoleTap: (_) {},
            flipForPlayerOne: flip,
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
    }

    final middle = () => tester.getCenter(find.byType(BoardView)).dy;

    await pump(player: 0, flip: false);
    expect(tester.getCenter(hole(0)).dy, greaterThan(middle()));
    // Play runs left to right along the bottom row.
    expect(
      tester.getCenter(hole(0)).dx,
      lessThan(tester.getCenter(hole(5)).dx),
    );

    await pump(player: 1, flip: true);
    expect(tester.getCenter(hole(6)).dy, greaterThan(middle()));
    expect(
      tester.getCenter(hole(6)).dx,
      lessThan(tester.getCenter(hole(11)).dx),
    );
  });
}

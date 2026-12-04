import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/engine/events.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/turn.dart';
import 'package:gebeta/ui/board/board_model.dart';
import 'package:gebeta/ui/board/pebbles.dart';
import 'package:gebeta/ui/board/turn_frame.dart';
import 'package:gebeta/ui/board/turn_player.dart';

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

TurnPlayer playerFor(GameState state, List<GameEvent> events) =>
    TurnPlayer(model: BoardModel.fromState(state), events: events);

int total(GameState s) =>
    s.holes.fold<int>(0, (a, b) => a + b) + s.pits[0] + s.pits[1];

/// Checks what must be true of every frame, and returns a problem or null.
String? check(TurnFrame f, int expectedTotal) {
  if (f.total != expectedTotal) {
    return 'seeds on screen: ${f.total}, expected $expectedTotal';
  }
  if (f.holes.any((n) => n < 0) || f.pits.any((n) => n < 0) || f.hand < 0) {
    return 'a negative count';
  }
  for (final s in f.seeds) {
    if (s.t < 0 || s.t > 1) return 'a flying seed at t = ${s.t}';
    if (s.shade < 0 || s.shade >= pebbleShades) return 'shade ${s.shade}';
    if (s.from == s.to) return 'a seed flying nowhere';
  }
  if (f.hand == 0 && f.seeds.any((s) => !isPit(s.to))) {
    return 'a sown seed in flight but nothing in the hand';
  }
  return null;
}

void main() {
  group('frames of spec example 3', () {
    test('at the start the board shows the position and nothing else', () {
      final f = frameOf(playerFor(example3, example3Events));
      expect(f.holes, example3.holes);
      expect(f.pits, [0, 0]);
      expect(f.hand, 0);
      expect(f.seeds, isEmpty);
      expect(f.selected, 3); // the lift has begun
      expect(f.handAt, null);
    });

    test(
      'during the lift the hole is selected and the seed is still there',
      () {
        final p = playerFor(example3, example3Events)..update(0.1);
        final f = frameOf(p);
        // One seed: it leaves only when the lift is over (floor of 0.5 * 1).
        expect(f.holes[3], 1);
        expect(f.selected, 3);
        expect(f.hand, 0);
      },
    );

    test('during the sow one seed flies from the lifted hole to hole 4', () {
      final p = playerFor(example3, example3Events)..update(0.2 + 0.11);
      final f = frameOf(p);
      expect(f.selected, null);
      expect(f.holes[3], 0);
      expect(f.holes[4], 0, reason: 'the seed has not landed yet');
      expect(f.hand, 1, reason: 'the flying seed is in the hand');
      expect(f.handAt, 3);
      expect(f.seeds.length, 1);
      expect(f.seeds.single.from, 3);
      expect(f.seeds.single.to, 4);
      expect(f.seeds.single.t, closeTo(0.5, 1e-9));
    });

    test('during the capture seeds leave hole 7 for pit 0', () {
      final p = playerFor(example3, example3Events)..update(0.2 + 0.22 + 0.225);
      final f = frameOf(p);
      expect(f.holes[4], 1, reason: 'the sown seed has landed');
      expect(f.holes[7], 1, reason: 'one of the two has left');
      expect(f.pits, [1, 0]);
      expect(f.hand, 0);
      expect(f.seeds.length, 1);
      expect(f.seeds.single.from, 7);
      expect(f.seeds.single.to, pitPlace(0));
    });

    test('at the end the board shows the final position and nothing flies', () {
      final p = playerFor(example3, example3Events)..update(10);
      final f = frameOf(p);
      expect(f.holes, [0, 0, 0, 0, 1, 2, 3, 0, 5, 0, 0, 4]);
      expect(f.pits, [2, 0]);
      expect(f.hand, 0);
      expect(f.seeds, isEmpty);
      expect(f.selected, null);
      expect(f.handAt, null);
    });
  });

  group('lifting many seeds', () {
    // Spec example 1: the first lift takes 4 seeds out of hole 2.
    final start = GameState(
      holes: List<int>.filled(12, 4),
      pits: [0, 0],
      player: 0,
    );
    final events = applyMove(start, 2).events;

    test('the seeds leave the hole one after the other', () {
      final shown = <int>[];
      for (final t in [0.0, 0.06, 0.11, 0.16, 0.199]) {
        final p = playerFor(start, events)..update(t);
        shown.add(frameOf(p).holes[2]);
      }
      expect(shown, [4, 3, 2, 1, 1]);
    });

    test('and arrive in the hand', () {
      final p = playerFor(start, events)..update(0.16);
      final f = frameOf(p);
      expect(f.hand, 3);
      expect(f.handAt, 2);
      expect(f.total, 48);
    });
  });

  group('a long capture', () {
    test('at most six seeds fly, however many are captured', () {
      // Hole 3 sows its seed into the empty hole 4, whose opposite hole 7
      // holds 12 seeds: all 12 are captured.
      final start = GameState(
        holes: [0, 0, 0, 1, 0, 0, 0, 12, 0, 0, 0, 0],
        pits: [0, 0],
        player: 0,
      );
      final result = applyMove(start, 3);
      final capture = result.events.whereType<CaptureEvent>().single;
      expect(capture.seeds, 12);
      final p = playerFor(start, result.events);
      var most = 0;
      while (!p.isDone) {
        p.update(1 / 60);
        most = max(most, frameOf(p).seeds.length);
      }
      expect(most, maxCaptureSeeds);
    });
  });

  group('every frame of every turn', () {
    final traceFile = File('../tests/event_traces.json');
    final traceText =
        traceFile.existsSync() ? traceFile.readAsStringSync() : '';
    if (traceText.trim().isEmpty) {
      test(
        'the reference traces',
        () {},
        skip: 'tests/event_traces.json is missing or empty',
      );
    } else {
      final traces = jsonDecode(traceText) as Map<String, dynamic>;
      for (final t in traces['cases'] as List<dynamic>) {
        final name = t['name'] as String;
        test('trace $name: seeds are never created or lost on screen', () {
          final start = GameState(
            holes: List<int>.from(t['holes'] as List),
            pits: List<int>.from(t['pits'] as List),
            player: t['player'] as int,
          );
          final events = [
            for (final e in t['events'] as List<dynamic>)
              GameEvent.fromJson(e as List<dynamic>),
          ];
          final p = playerFor(start, events);
          var frames = 0;
          while (true) {
            final problem = check(frameOf(p), total(start));
            expect(problem, null, reason: '$name frame $frames: $problem');
            if (p.isDone) break;
            p.update(1 / 60);
            frames++;
          }
          final last = frameOf(p);
          expect(last.hand, 0);
          expect(last.seeds, isEmpty);
          expect(last.selected, null);
        });
      }
    }

    test('5,000 random turns, frame by frame, with the real engine', () {
      final random = Random(9);
      var checked = 0;
      while (checked < 5000) {
        var s = GameState(
          holes: List<int>.filled(12, 4),
          pits: [0, 0],
          player: random.nextInt(2),
        );
        while (s.turns < 300 && checked < 5000) {
          final start = s.player == 0 ? 0 : 6;
          final moves = [
            for (var h = start; h < start + 6; h++)
              if (s.holes[h] > 0) h,
          ];
          if (moves.isEmpty) break;
          final result = applyMove(s, moves[random.nextInt(moves.length)]);
          // A turn of more than 200 events is checked every 7th frame, to keep
          // the test fast; the others every frame.
          final long = result.events.length > 200;
          final p = playerFor(s, result.events);
          var frame = 0;
          while (true) {
            if (!long || frame % 7 == 0) {
              final problem = check(frameOf(p), 48);
              expect(problem, null, reason: 'from $s frame $frame: $problem');
            }
            if (p.isDone) break;
            p.update(1 / 60);
            frame++;
          }
          final last = frameOf(p);
          expect(last.holes, result.state.holes);
          expect(last.pits, result.state.pits);
          s = result.state;
          checked++;
        }
      }
    });
  });

  test('pitPlace and isPit tell holes and pits apart', () {
    expect(pitPlace(0), 12);
    expect(pitPlace(1), 13);
    for (var h = 0; h < 12; h++) {
      expect(isPit(h), false);
    }
    expect(isPit(pitPlace(0)), true);
    expect(isPit(pitPlace(1)), true);
    expect(total(example3), 17);
  });
}

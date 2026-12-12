import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/greedy.dart';
import 'package:gebeta/ai/minimax.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// A1-04 "done when": the Dart search gives the value and the best moves of every
// case of tests/minimax_cases.json (A1-02). A failure names the case and the field
// that differs. A file with a version this runner does not know is refused.

const int _knownVersion = 1;

GameState _stateOf(Map<String, dynamic> c) => GameState(
      holes: List<int>.from(c['holes'] as List),
      pits: List<int>.from(c['pits'] as List),
      player: c['player'] as int,
      turns: c['turns'] as int,
    );

void main() {
  final file = File('../tests/minimax_cases.json');
  final text = file.existsSync() ? file.readAsStringSync().trim() : '';

  if (text.isEmpty) {
    test(
      'the Dart search passes minimax_cases.json',
      () {},
      skip: 'tests/minimax_cases.json is missing or empty',
    );
  } else {
    final data = jsonDecode(text) as Map<String, dynamic>;
    if (data['version'] != _knownVersion) {
      test('version is known', () {
        fail(
          'minimax_cases.json has version ${data['version']}, runner knows '
          '$_knownVersion; update the runner',
        );
      });
    } else {
      test('minimaxValue and minimaxBestMoves pass every case', () {
        final cases = data['cases'] as List<dynamic>;
        expect(cases.length, greaterThanOrEqualTo(50));
        final problems = <String>[];
        for (final raw in cases) {
          final c = raw as Map<String, dynamic>;
          final name = c['name'] as String;
          final state = _stateOf(c);
          final depth = c['depth'] as int;
          final value = minimaxValue(state, depth);
          if (value != c['value']) {
            problems.add('$name: value expected ${c['value']}, got $value');
          }
          final best = legalMoves(state).isEmpty
              ? <int>[]
              : minimaxBestMoves(state, depth);
          final expected = List<int>.from(c['best_moves'] as List);
          if (best.join(',') != expected.join(',')) {
            problems.add('$name: best_moves expected $expected, got $best');
          }
        }
        expect(problems, isEmpty, reason: problems.take(10).join('\n'));
      });

      test('minimaxMove plays one of the best moves of every case', () {
        final cases = data['cases'] as List<dynamic>;
        final problems = <String>[];
        var seed = 0;
        for (final raw in cases) {
          final c = raw as Map<String, dynamic>;
          final state = _stateOf(c);
          final best = List<int>.from(c['best_moves'] as List);
          if (best.isEmpty) {
            continue;
          }
          final move = minimaxMove(state, c['depth'] as int, Random(seed++));
          if (!best.contains(move)) {
            problems.add('${c['name']}: played $move, best moves $best');
          }
        }
        expect(problems, isEmpty, reason: problems.take(10).join('\n'));
      });
    }
  }

  final start = GameState(holes: List.filled(12, 4), pits: [0, 0], player: 0);
  final over = GameState(
    holes: [0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 4, 4],
    pits: [10, 14],
    player: 0,
  );

  test('randomMove and greedyMove play legal moves', () {
    final random = Random(1);
    var state = start;
    while (!isGameOver(state)) {
      final a = randomMove(state, random);
      final b = greedyMove(state, random);
      expect(legalMoves(state), contains(a));
      expect(legalMoves(state), contains(b));
      state = applyMove(state, a).state;
    }
  });

  test('greedyMove plays a move with the largest pit gain', () {
    final random = Random(2);
    var state = start;
    while (!isGameOver(state)) {
      final gains = [for (final m in legalMoves(state)) pitGain(state, m)];
      final move = greedyMove(state, random);
      expect(pitGain(state, move), gains.reduce(max));
      state = applyMove(state, randomMove(state, random)).state;
    }
  });

  test('no legal move: the players throw StateError', () {
    final random = Random(3);
    expect(() => randomMove(over, random), throwsStateError);
    expect(() => greedyMove(over, random), throwsStateError);
    expect(() => minimaxMove(over, 2, random), throwsStateError);
  });

  test('the end of the game is valued (mine - theirs) * 10', () {
    // player 0 has no seeds: player 1 keeps the 24 seeds on their side.
    expect(minimaxValue(over, 3), (10 - (14 + 24)) * 10);
    expect(minimaxBestMoves(over, 3), isEmpty);
  });

  test('depth zero is the difference of the pits', () {
    final state = start.copyWith(pits: [5, 2]);
    expect(minimaxValue(state, 0), 3);
  });

  test('depth must be at least 1 for the best moves and the move', () {
    expect(() => minimaxBestMoves(start, 0), throwsArgumentError);
    expect(() => minimaxMove(start, 0, Random(1)), throwsArgumentError);
  });

  test('minimaxMove plays whole games with legal moves', () {
    final random = Random(4);
    var state = start;
    while (!isGameOver(state)) {
      final move = minimaxMove(state, 3, random);
      expect(legalMoves(state), contains(move));
      state = applyMove(state, move).state;
    }
  });

  test('the search sizes are counted', () {
    minimaxSteps = 0;
    minimaxValue(start, 3);
    expect(minimaxSteps, greaterThan(1));
  });
}

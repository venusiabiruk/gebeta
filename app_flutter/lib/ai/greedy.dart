import 'dart:math';

import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// The Python twin is engine_python/gebeta/players.py (random_player,
// greedy_player). A player is never asked to move when there is no legal move,
// so both functions throw a StateError in that case.

/// A uniformly random legal move.
int randomMove(GameState state, Random random) {
  final moves = legalMoves(state);
  if (moves.isEmpty) {
    throw StateError('No legal moves');
  }
  return moves[random.nextInt(moves.length)];
}

/// How much the mover's pit grows by playing [hole].
int pitGain(GameState state, int hole) {
  final child = applyMove(state, hole).state;
  return child.pits[state.player] - state.pits[state.player];
}

/// The move with the largest pit gain; uniformly random among ties.
int greedyMove(GameState state, Random random) {
  final moves = legalMoves(state);
  if (moves.isEmpty) {
    throw StateError('No legal moves');
  }
  var best = -1;
  final bestMoves = <int>[];
  for (final move in moves) {
    final gain = pitGain(state, move);
    if (gain > best) {
      best = gain;
      bestMoves
        ..clear()
        ..add(move);
    } else if (gain == best) {
      bestMoves.add(move);
    }
  }
  return bestMoves[random.nextInt(bestMoves.length)];
}

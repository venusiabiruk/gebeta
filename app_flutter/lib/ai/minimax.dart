import 'dart:math';

import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// The Python twin is engine_python/gebeta/players.py (negamax, minimax_value,
// minimax_best_moves, minimax_player). The same negamax, the same move order and
// the same tie handling, so that both pass tests/minimax_cases.json.
//
// Depth counts turns, where one turn is one applyMove including all its relays.
// A score is always from the point of view of the player to move. The 300-turn
// cap is not applied inside the search.

/// Any integer larger than 1000 will do (guide, section 6): no score gets near it.
const int infinity = 1000000;

/// Counts the steps (calls of negamax) of every search, so that the size of a
/// search can be measured. Set it to 0 before measuring.
int minimaxSteps = 0;

/// The value of [state] for the player to move, searching [depth] turns.
///
/// * The mover has no seeds: the game is over. The other player keeps the seeds
///   on their own side, and the value is (mine - theirs) * 10.
/// * depth 0: the difference of the pits, mine - theirs.
/// * Otherwise: the best of the moves, each valued as minus the value of the
///   position it leads to.
int negamax(GameState state, int depth, int alpha, int beta) {
  minimaxSteps++;
  final moves = legalMoves(state);
  final me = state.player;
  final them = 1 - me;
  if (moves.isEmpty) {
    var theirSide = 0;
    final start = them == 0 ? 0 : 6;
    for (var hole = start; hole < start + 6; hole++) {
      theirSide += state.holes[hole];
    }
    final mine = state.pits[me];
    final theirs = state.pits[them] + theirSide;
    return (mine - theirs) * 10;
  }
  if (depth == 0) {
    return state.pits[me] - state.pits[them];
  }

  final children = <_Child>[];
  for (final move in moves) {
    final child = applyMove(state, move).state;
    children.add(_Child(child.pits[me] - state.pits[me], child));
  }
  // Largest gain first. The sort must be stable: equal gains keep the
  // increasing order of the holes. Dart's List.sort is not guaranteed to be
  // stable, so the position in the list breaks the ties.
  final order = List<int>.generate(children.length, (i) => i)
    ..sort((a, b) {
      final byGain = children[b].gain.compareTo(children[a].gain);
      return byGain != 0 ? byGain : a.compareTo(b);
    });

  var best = -infinity;
  for (final i in order) {
    final value = -negamax(children[i].state, depth - 1, -beta, -alpha);
    best = max(best, value);
    alpha = max(alpha, best);
    if (alpha >= beta) {
      break;
    }
  }
  return best;
}

class _Child {
  _Child(this.gain, this.state);
  final int gain;
  final GameState state;
}

/// negamax over the whole window: the exact value of [state].
int minimaxValue(GameState state, int depth) {
  return negamax(state, depth, -infinity, infinity);
}

/// Every legal move whose own value is the best, in increasing order.
///
/// The value of a move is -negamax(child, depth - 1, -inf, +inf), searched with
/// a full window and no shortcuts, so that ties are found exactly. [depth] is at
/// least 1 (otherwise an [ArgumentError]). Empty when there is no legal move.
List<int> minimaxBestMoves(GameState state, int depth) {
  if (depth < 1) {
    throw ArgumentError.value(depth, 'depth', 'must be at least 1');
  }
  final moves = legalMoves(state);
  final values = <int>[];
  for (final move in moves) {
    final child = applyMove(state, move).state;
    values.add(-negamax(child, depth - 1, -infinity, infinity));
  }
  if (values.isEmpty) {
    return <int>[];
  }
  final best = values.reduce(max);
  return [
    for (var i = 0; i < moves.length; i++)
      if (values[i] == best) moves[i],
  ];
}

/// Searches [depth] turns ahead and returns a best move, chosen uniformly among
/// the equally good ones.
///
/// The legal moves are shuffled, then evaluated in that order with alpha-beta;
/// the best move is replaced only by a strictly larger value, so the first of
/// the best moves in the shuffled order wins, which is uniform.
int minimaxMove(GameState state, int depth, Random random) {
  if (depth < 1) {
    throw ArgumentError.value(depth, 'depth', 'must be at least 1');
  }
  final moves = legalMoves(state);
  if (moves.isEmpty) {
    throw StateError('No legal moves');
  }
  moves.shuffle(random);
  var bestMove = moves.first;
  var bestValue = -infinity;
  var alpha = -infinity;
  for (final move in moves) {
    final child = applyMove(state, move).state;
    final value = -negamax(child, depth - 1, -infinity, -alpha);
    if (value > bestValue) {
      bestValue = value;
      bestMove = move;
    }
    alpha = max(alpha, bestValue);
  }
  return bestMove;
}

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:gebeta/ai/greedy.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/ai/minimax.dart';
import 'package:gebeta/ai/network.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';

/// How the app asks for a move (guide section 6).
abstract class AiService {
  /// Loads the weights asset if there is one.
  Future<void> init();

  /// Returns a hole number that is a legal move for state.player.
  /// Throws StateError if there are none.
  /// Never returns sooner than 600 ms after the call.
  Future<int> chooseMove(GameState state, Level level, {Random? random});
}

/// A pretend AI so Person 2 can build and test before the real one exists.
/// It plays the lowest legal hole after the 600 ms pause.
class FakeAiService implements AiService {
  @override
  Future<void> init() async {}

  @override
  Future<int> chooseMove(GameState state, Level level, {Random? random}) async {
    final moves = _legalHoles(state);
    if (moves.isEmpty) {
      throw StateError('No legal moves');
    }
    await Future<void>.delayed(const Duration(milliseconds: 600));
    return moves.first;
  }

  // Same rule as legalMoves in rules.dart (the mover's holes that hold seeds,
  // in increasing order). Kept here so this file does not depend on Person 2's
  // rules.dart, which is still empty.
  List<int> _legalHoles(GameState state) {
    final start = state.player == 0 ? 0 : 6;
    return [
      for (var h = start; h < start + 6; h++)
        if (state.holes[h] > 0) h,
    ];
  }
}

/// The real AI service: greedy, minimax and (when it is ready) the network.
///
/// * Novice, Amateur and Master play as configFor says.
/// * It never answers sooner than [minimumTime] (600 ms) after chooseMove was
///   called. The wait runs while the search runs, it is not added to it.
/// * A single legal move is returned without any search, after the same wait.
/// * Master uses the network only when manifest.json says useNetworkForMaster
///   is true and the network loaded. Otherwise it plays minimax depth 8, and
///   init logs why.
class LocalAiService implements AiService {
  LocalAiService({
    this.minimumTime = const Duration(milliseconds: 600),
    Future<String> Function(String path)? loadAsset,
    this.loadNetwork,
    this.useIsolate = true,
    void Function(String message)? log,
  })  : _loadAsset = loadAsset ?? ((path) => rootBundle.loadString(path)),
        _log = log ?? debugPrint;

  static const String manifestPath = 'assets/model/manifest.json';

  /// The shortest time between the call of chooseMove and its answer.
  final Duration minimumTime;
  /// False runs the search on this thread, so tests can count its steps.
  final bool useIsolate;
  /// Loads the network, or returns null when there is none. Optional.
  final Future<GebetaNetwork?> Function()? loadNetwork;

  final Future<String> Function(String path) _loadAsset;
  final void Function(String message) _log;

  GebetaNetwork? _network;

  /// True when Master plays with the network, false when it plays minimax.
  bool get usesNetwork => _network != null;

  @override
  Future<void> init() async {
    _network = null;
    var flag = false;
    try {
      final text = await _loadAsset(manifestPath);
      final manifest = jsonDecode(text) as Map<String, dynamic>;
      flag = manifest['useNetworkForMaster'] == true;
    } catch (e) {
      _log('AI fallback: manifest.json could not be read ($e); '
          'Master plays minimax depth 8');
      return;
    }
    if (!flag) {
      _log('AI fallback: manifest says useNetworkForMaster is false; '
          'Master plays minimax depth 8');
      return;
    }
    final loader = loadNetwork;
    if (loader == null) {
      _log('AI fallback: no network loader; Master plays minimax depth 8');
      return;
    }
    try {
      final network = await loader();
      if (network == null) {
        _log('AI fallback: the network did not load; '
            'Master plays minimax depth 8');
        return;
      }
      _network = network;
    } catch (e) {
      _log('AI fallback: the network failed to load ($e); '
          'Master plays minimax depth 8');
    }
  }

  @override
  Future<int> chooseMove(GameState state, Level level, {Random? random}) async {
    final moves = legalMoves(state);
    if (moves.isEmpty) {
      throw StateError('No legal moves');
    }
    // The timer starts now, so the search time counts towards the wait.
    final pause = Future<void>.delayed(minimumTime);
    final move = moves.length == 1
        ? moves.first
        : await _search(state, level, random ?? Random());
    await pause;
    return move;
  }

  Future<int> _search(GameState state, Level level, Random random) async {
    final config = configFor(level);
    if (config.randomPercent > 0 &&
        random.nextDouble() * 100 < config.randomPercent) {
      return randomMove(state, random);
    }
    if (level == Level.master) {
      final network = _network;
      if (network != null) {
        final hole = network.chooseMove(state);
        if (legalMoves(state).contains(hole)) {
          return hole;
        }
        _log('AI fallback: the network played an illegal hole $hole; '
            'minimax depth ${config.depth} plays instead');
      }
    }
    if (config.kind == AiKind.greedy) {
      return greedyMove(state, random);
    }
    // A deep search takes longer than a frame, so it runs in another isolate
    // and the board keeps animating. (On the web it still runs in place.)
    final seed = random.nextInt(1 << 31);
        final job = (state, config.depth, seed);
    if (!useIsolate) return _minimaxSearch(job);
    return compute(_minimaxSearch, job);
  }
}

int _minimaxSearch((GameState, int, int) job) {
  final (state, depth, seed) = job;
  return minimaxMove(state, depth, Random(seed));
}

import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/ai_service.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/ai/minimax.dart';
import 'package:gebeta/ai/network.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// The "done when": all three levels return legal moves, and the service keeps
// its promises: 600 ms minimum, StateError without a legal move, no search for a
// single legal move, and Master falls back to minimax unless the network is ready.
// Every test uses a seeded Random, so the results do not change between runs.

/// A network that always plays the same hole.
class _FixedNetwork implements GebetaNetwork {
  _FixedNetwork(this.hole);
  final int hole;
  int calls = 0;

  @override
  int chooseMove(GameState state) {
    calls++;
    return hole;
  }
}

String _manifest(bool flag) => '{"useNetworkForMaster":$flag}';

LocalAiService _service({
  String Function()? manifest,
  Future<GebetaNetwork?> Function()? loadNetwork,
  List<String>? logs,
  bool useIsolate = false,
}) {
  return LocalAiService(
    minimumTime: Duration.zero,
    loadAsset: (path) async => (manifest ?? () => _manifest(false))(),
    loadNetwork: loadNetwork,
    log: (message) => logs?.add(message),
    useIsolate: useIsolate,
  );
}

/// Positions of one random game, one in every [every] turns.
List<GameState> _positions(int seed, int every) {
  final random = Random(seed);
  var state = GameState(holes: List.filled(12, 4), pits: [0, 0], player: 0);
  final positions = <GameState>[];
  while (!isGameOver(state)) {
    if (state.turns % every == 0) positions.add(state);
    final moves = legalMoves(state);
    state = applyMove(state, moves[random.nextInt(moves.length)]).state;
  }
  return positions;
}

void main() {
  final start = GameState(holes: List.filled(12, 4), pits: [0, 0], player: 0);

  group('configFor', () {
    test('Novice is greedy with 50% random moves', () {
      final c = configFor(Level.novice);
      expect(c.kind, AiKind.greedy);
      expect(c.randomPercent, 50);
    });

    test('Amateur is minimax depth 4 with 10% random moves', () {
      final c = configFor(Level.amateur);
      expect(c.kind, AiKind.minimax);
      expect(c.depth, 4);
      expect(c.randomPercent, 10);
    });

    test('Master is minimax depth 8 with 0% random moves', () {
      final c = configFor(Level.master);
      expect(c.kind, AiKind.minimax);
      expect(c.depth, 8);
      expect(c.randomPercent, 0);
    });
  });

  group('chooseMove', () {
    test('the background search picks the same move', () async {
      final direct = _service();
      final background = _service(useIsolate: true);
      await direct.init();
      await background.init();
      final a = await direct.chooseMove(start, Level.master, random: Random(5));
      final b =
          await background.chooseMove(start, Level.master, random: Random(5));
      expect(b, a);
    });
    test('every level returns a legal hole', () async {
      final ai = _service();
      await ai.init();
      for (final level in Level.values) {
        final positions = _positions(11, level == Level.master ? 40 : 7);
        expect(positions, isNotEmpty);
        var seed = 0;
        for (final state in positions) {
          final move =
              await ai.chooseMove(state, level, random: Random(seed++));
          expect(legalMoves(state), contains(move), reason: '$level $state');
        }
      }
    });

    test('the same seed gives the same move', () async {
      final ai = _service();
      await ai.init();
      for (final level in Level.values) {
        final a = await ai.chooseMove(start, level, random: Random(5));
        final b = await ai.chooseMove(start, level, random: Random(5));
        expect(a, b, reason: '$level');
      }
    });

    test('throws StateError when there is no legal move', () async {
      final ai = _service();
      final over = GameState(
        holes: [0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 4, 4],
        pits: [10, 14],
        player: 0,
      );
      for (final level in Level.values) {
        expect(
          () => ai.chooseMove(over, level, random: Random(1)),
          throwsStateError,
        );
      }
    });

    test('a single legal move is returned without a search', () async {
      final ai = _service();
      await ai.init();
      final one = GameState(
        holes: [0, 0, 3, 0, 0, 0, 4, 4, 4, 4, 4, 4],
        pits: [0, 0],
        player: 0,
      );
      for (final level in Level.values) {
        minimaxSteps = 0;
        final move = await ai.chooseMove(one, level, random: Random(1));
        expect(move, 2);
        expect(minimaxSteps, 0, reason: '$level searched');
      }
    });

    test('never answers sooner than 600 ms, a single move included', () async {
      final ai = LocalAiService(
        loadAsset: (path) async => _manifest(false),
        log: (_) {},
      );
      final one = GameState(
        holes: [0, 0, 3, 0, 0, 0, 4, 4, 4, 4, 4, 4],
        pits: [0, 0],
        player: 0,
      );
      for (final state in [start, one]) {
        final watch = Stopwatch()..start();
        await ai.chooseMove(state, Level.novice, random: Random(1));
        expect(watch.elapsedMilliseconds, greaterThanOrEqualTo(590));
      }
    });
  });

  group('Master and the network', () {
    test('flag false: minimax, and the fallback is logged', () async {
      final logs = <String>[];
      final network = _FixedNetwork(3);
      final ai = _service(
        manifest: () => _manifest(false),
        loadNetwork: () async => network,
        logs: logs,
      );
      await ai.init();
      expect(ai.usesNetwork, isFalse);
      expect(logs.single, contains('fallback'));
      await ai.chooseMove(start, Level.master, random: Random(1));
      expect(network.calls, 0);
    });

    test('flag true and the network loaded: Master asks the network', () async {
      final logs = <String>[];
      final network = _FixedNetwork(3);
      final ai = _service(
        manifest: () => _manifest(true),
        loadNetwork: () async => network,
        logs: logs,
      );
      await ai.init();
      expect(ai.usesNetwork, isTrue);
      expect(logs, isEmpty);
      minimaxSteps = 0;
      final move = await ai.chooseMove(start, Level.master, random: Random(1));
      expect(move, 3);
      expect(minimaxSteps, 0);
      expect(network.calls, 1);
    });

    test('the other levels do not use the network', () async {
      final network = _FixedNetwork(3);
      final ai = _service(
        manifest: () => _manifest(true),
        loadNetwork: () async => network,
      );
      await ai.init();
      await ai.chooseMove(start, Level.novice, random: Random(1));
      await ai.chooseMove(start, Level.amateur, random: Random(1));
      expect(network.calls, 0);
    });

    test('flag true but the network did not load: fallback logged', () async {
      for (final loader in <Future<GebetaNetwork?> Function()?>[
        null,
        () async => null,
        () async => throw StateError('bad weights'),
      ]) {
        final logs = <String>[];
        final ai = _service(
          manifest: () => _manifest(true),
          loadNetwork: loader,
          logs: logs,
        );
        await ai.init();
        expect(ai.usesNetwork, isFalse);
        expect(logs.single, contains('fallback'));
        final move =
            await ai.chooseMove(start, Level.master, random: Random(1));
        expect(legalMoves(start), contains(move));
      }
    });

    test('an unreadable manifest is a fallback, not a crash', () async {
      final logs = <String>[];
      final ai = LocalAiService(
        minimumTime: Duration.zero,
        loadAsset: (path) async => throw StateError('missing'),
        log: logs.add,
      );
      await ai.init();
      expect(ai.usesNetwork, isFalse);
      expect(logs.single, contains('fallback'));
    });

    test('an illegal network move falls back to minimax', () async {
      final logs = <String>[];
      final ai = _service(
        manifest: () => _manifest(true),
        loadNetwork: () async => _FixedNetwork(9), // not player 0's hole
        logs: logs,
      );
      await ai.init();
      final move = await ai.chooseMove(start, Level.master, random: Random(1));
      expect(legalMoves(start), contains(move));
      expect(logs.single, contains('illegal'));
    });
  });
}

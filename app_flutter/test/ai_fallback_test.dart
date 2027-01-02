import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/ai_service.dart';
import 'package:gebeta/ai/levels.dart';
import 'package:gebeta/ai/minimax.dart';
import 'package:gebeta/ai/network.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// A bad or missing manifest.json or weights file never breaks the game:
// Master plays minimax and exactly one "AI fallback:" line is logged.

const _on = '{"useNetworkForMaster":true}';

/// The real weights file, changed by [spoil].
String _spoiled(void Function(Map<String, dynamic> j) spoil) {
  final j = jsonDecode(File(Network.assetPath).readAsStringSync())
      as Map<String, dynamic>;
  spoil(j);
  return jsonEncode(j);
}

Map<String, dynamic> _layer(Map<String, dynamic> j, int i) =>
    (j['layers'] as List)[i] as Map<String, dynamic>;

/// The service with the real weights loader. A null text is a missing file.
LocalAiService _service(String? manifest, String? weights, List<String> logs) {
  Future<String> load(String path) async {
    final text = path == LocalAiService.manifestPath ? manifest : weights;
    if (text == null) throw StateError('missing asset $path');
    return text;
  }

  return LocalAiService(
    minimumTime: Duration.zero,
    loadAsset: load,
    loadNetwork: () => loadNetworkAsset(loadAsset: load),
    log: logs.add,
  );
}

void main() {
  final start = GameState(holes: List.filled(12, 4), pits: [0, 0], player: 0);
  final good = File(Network.assetPath).readAsStringSync();
  final half = good.substring(0, good.length ~/ 2);

  // (manifest.json, weights file)
  final cases = <String, (String?, String?)>{
    'manifest missing': (null, good),
    'manifest empty': ('', good),
    'manifest invalid JSON': ('{not json', good),
    'manifest truncated': ('{"useNetworkForMaster":tr', good),
    'weights missing': (_on, null),
    'weights empty': (_on, ''),
    'weights invalid JSON': (_on, '{not json'),
    'weights truncated': (_on, half),
    'wrong format': (_on, _spoiled((j) => j['format'] = 'other')),
    'wrong version': (_on, _spoiled((j) => j['version'] = 2)),
    'wrong layer shape': (_on, _spoiled((j) => _layer(j, 0)['in'] = 12)),
    'missing weight row': (
      _on,
      _spoiled((j) => (_layer(j, 1)['weights'] as List).removeLast()),
    ),
  };

  late final List<int> best;
  setUpAll(() => best = minimaxBestMoves(start, 8));

  cases.forEach((name, files) {
    test('$name: Master plays minimax and logs one line', () async {
      final logs = <String>[];
      final ai = _service(files.$1, files.$2, logs);

      await ai.init();
      final move = await ai.chooseMove(start, Level.master, random: Random(1));

      expect(ai.usesNetwork, isFalse);
      expect(logs, hasLength(1));
      expect(logs.single, startsWith('AI fallback:'));
      expect(best, contains(move));
    });
  });

  test('a full game at every level works with no weights file', () async {
    final ai = _service(_on, null, <String>[]);
    await ai.init();
    for (final level in Level.values) {
      final random = Random(2);
      var state = start;
      while (!isGameOver(state) && state.turns < 300) {
        final move = await ai.chooseMove(state, level, random: random);
        expect(legalMoves(state), contains(move), reason: '$level');
        state = applyMove(state, move).state;
      }
    }
  }, timeout: const Timeout(Duration(minutes: 5)));
}

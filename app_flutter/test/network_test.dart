import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:gebeta/ai/network.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

// Parity with engine_python/ai/infer_reference.py (guide sections 5 and 6),
// move choice, and the refusal of bad weights files.

const _weightsPath = 'assets/model/model_weights.json';

Map<String, dynamic> _read(String path) =>
    jsonDecode(File(path).readAsStringSync()) as Map<String, dynamic>;

/// A valid weights file whose policy logits are always [logits].
Map<String, dynamic> _fixed(List<double> logits) {
  Map<String, dynamic> layer(
    String name,
    int inputs,
    int outputs,
    String activation, [
    List<double>? bias,
  ]) =>
      {
        'name': name,
        'in': inputs,
        'out': outputs,
        'activation': activation,
        'weights': [
          for (var o = 0; o < outputs; o++) List<num>.filled(inputs, 0),
        ],
        'bias': bias ?? List<num>.filled(outputs, 0),
      };
  return {
    'format': 'gebeta-mlp',
    'version': 1,
    'input_size': 14,
    'input_scale': 48,
    'layers': [
      layer('h1', 14, 128, 'relu'),
      layer('h2', 128, 128, 'relu'),
      layer('policy', 128, 6, 'linear', logits),
      layer('value', 128, 1, 'tanh'),
    ],
  };
}

/// Positions of random games, with both players to move.
List<GameState> _positions(int count) {
  final random = Random(1);
  final positions = <GameState>[];
  while (positions.length < count) {
    var state = GameState(
      holes: List.filled(12, 4),
      pits: [0, 0],
      player: random.nextInt(2),
    );
    while (!isGameOver(state) && positions.length < count) {
      positions.add(state);
      final moves = legalMoves(state);
      state = applyMove(state, moves[random.nextInt(moves.length)]).state;
    }
  }
  return positions;
}

void main() {
  test('every logit and value of the parity file is within its tolerance', () {
    final file = _read('../tests/model_parity_cases.json');
    expect(file['version'], 1);
    final tolerance = (file['tolerance'] as num).toDouble();
    final network = Network.fromJson(_read('../${file['weights_file']}'));
    final cases = (file['cases'] as List).cast<Map<String, dynamic>>();
    expect(cases.length, 50);

    for (final c in cases) {
      final (logits, value) =
          network.forward(List<int>.from(c['encoded'] as List));
      final expected = c['logits'] as List;
      expect(logits.length, 6);
      for (var k = 0; k < 6; k++) {
        expect(logits[k], closeTo((expected[k] as num).toDouble(), tolerance),
            reason: '${c['name']} logit $k');
      }
      expect(value, closeTo((c['value'] as num).toDouble(), tolerance),
          reason: '${c['name']} value');
    }
  });

  test('pickMove never returns an illegal move', () {
    final network = Network.fromJson(_read(_weightsPath));
    final random = Random(2);
    for (final state in _positions(500)) {
      final legal = legalMoves(state);
      expect(legal, contains(network.pickMove(state)));
      expect(legal, contains(network.chooseMove(state)));
      expect(
        legal,
        contains(network.pickMove(state, temperature: 1, random: random)),
      );
    }
  });

  test('pickMove takes the largest legal logit, for either player', () {
    final network = Network.fromJson(_fixed([1, 2, 3, 4, 5, 6]));
    final holes = [1, 1, 1, 1, 0, 0, 1, 1, 1, 0, 0, 0];
    expect(
      network.pickMove(GameState(holes: holes, pits: [20, 21], player: 0)),
      3,
    );
    expect(
      network.pickMove(GameState(holes: holes, pits: [20, 21], player: 1)),
      8,
    );
  });

  test('a tie goes to the first of the mover\'s holes', () {
    final network = Network.fromJson(_fixed([0, 0, 0, 0, 0, 0]));
    final holes = List.filled(12, 4);
    expect(
      network.pickMove(GameState(holes: holes, pits: [0, 0], player: 0)),
      0,
    );
    expect(
      network.pickMove(GameState(holes: holes, pits: [0, 0], player: 1)),
      6,
    );
  });

  test('a temperature samples several moves, the same ones for a seed', () {
    final network = Network.fromJson(_fixed([0, 0, 0, 0, 0, 0]));
    final start = GameState(holes: List.filled(12, 4), pits: [0, 0], player: 0);
    List<int> draw() {
      final random = Random(3);
      return [
        for (var i = 0; i < 100; i++)
          network.pickMove(start, temperature: 1, random: random),
      ];
    }

    final first = draw();
    expect(first.toSet().length, greaterThan(1));
    expect(first, draw());
  });

  test('pickMove throws without a legal move', () {
    final network = Network.fromJson(_fixed([0, 0, 0, 0, 0, 0]));
    final over = GameState(
      holes: [0, 0, 0, 0, 0, 0, 4, 4, 4, 4, 4, 4],
      pits: [12, 12],
      player: 0,
    );
    expect(() => network.pickMove(over), throwsStateError);
  });

  test('a file that is not valid JSON or not an object is refused', () {
    expect(() => Network.fromJsonString('{not json'), throwsFormatException);
    expect(() => Network.fromJsonString('[1, 2]'), throwsFormatException);
  });

  test('a wrong header, layer or shape is refused', () {
    void refused(void Function(Map<String, dynamic> j) spoil) {
      final j = _fixed([0, 0, 0, 0, 0, 0]);
      spoil(j);
      expect(() => Network.fromJson(j), throwsFormatException);
    }

    Map<String, dynamic> layer(Map<String, dynamic> j, int i) =>
        (j['layers'] as List)[i] as Map<String, dynamic>;

    refused((j) => j['format'] = 'other');
    refused((j) => j['version'] = 2);
    refused((j) => j['input_scale'] = 24);
    refused((j) => j.remove('layers'));
    refused((j) => (j['layers'] as List).removeLast());
    refused((j) => layer(j, 0)['in'] = 12);
    refused((j) => layer(j, 1)['activation'] = 'linear');
    refused((j) => (layer(j, 2)['weights'] as List).removeLast());
    refused((j) => layer(j, 3)['bias'] = <num>[0, 0]);
    refused((j) => layer(j, 3)['bias'] = <Object>['0']);
  });

  test('loadNetworkAsset reads the weights asset', () async {
    final asked = <String>[];
    final network = await loadNetworkAsset(loadAsset: (path) async {
      asked.add(path);
      return File(path).readAsStringSync();
    });
    expect(asked, [_weightsPath]);
    expect(network.forward(List.filled(14, 0)).$1.length, 6);
  });
}

import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;
import 'package:gebeta/engine/encoding.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';

/// The Gebeta network as the AI service sees it (guide section 6): it looks at a
/// position and names a legal hole.
abstract class GebetaNetwork {
  /// A hole for state.player. The caller checks that it is a legal move.
  int chooseMove(GameState state);
}

/// The network of a "gebeta-mlp" weights file, run with plain double math.
/// It must match engine_python/ai/infer_reference.py within 0.0001.
class Network implements GebetaNetwork {
  Network._(this._h1, this._h2, this._policy, this._value);

  /// Where the app keeps the weights.
  static const String assetPath = 'assets/model/model_weights.json';

  static const int _inputScale = 48;

  final _Layer _h1;
  final _Layer _h2;
  final _Layer _policy;
  final _Layer _value;

  /// Builds the network from a decoded weights file. Throws [FormatException]
  /// if the format, version, input scale or any layer is not as expected.
  factory Network.fromJson(Map<String, dynamic> j) {
    if (j['format'] != 'gebeta-mlp' || j['version'] != 1) {
      throw const FormatException('not a gebeta-mlp version 1 file');
    }
    if (j['input_scale'] != _inputScale) {
      throw const FormatException('input_scale must be 48');
    }
    final layers = j['layers'];
    if (layers is! List || layers.length != 4) {
      throw const FormatException('there must be 4 layers');
    }
    return Network._(
      _Layer.fromJson(layers[0], 'h1', 14, 128, 'relu'),
      _Layer.fromJson(layers[1], 'h2', 128, 128, 'relu'),
      _Layer.fromJson(layers[2], 'policy', 128, 6, 'linear'),
      _Layer.fromJson(layers[3], 'value', 128, 1, 'tanh'),
    );
  }

  /// Builds the network from the text of a weights file. Throws
  /// [FormatException] if the text is not JSON or not a valid weights file.
  factory Network.fromJsonString(String text) {
    final decoded = jsonDecode(text);
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('the weights file must hold a JSON object');
    }
    return Network.fromJson(decoded);
  }

  /// (6 policy logits, value) for one encode(state).
  (List<double>, double) forward(List<int> x14) {
    if (x14.length != 14) {
      throw ArgumentError.value(x14.length, 'x14', 'must hold 14 numbers');
    }
    final x = [for (final seeds in x14) seeds / _inputScale];
    final a1 = _relu(_h1.apply(x));
    final a2 = _relu(_h2.apply(a1));
    final logits = _policy.apply(a2);
    final v = _value.apply(a2)[0];
    // tanh, written so that large numbers do not overflow.
    final e = exp(-2 * v.abs());
    final value = v.sign * (1 - e) / (1 + e);
    return (logits, value);
  }

  /// The hole to play for state.player. With [temperature] 0 it is the legal
  /// move with the largest logit (ties: the first of the mover's holes).
  /// Above 0 it is drawn from the softmax of the legal logits.
  int pickMove(GameState s, {double temperature = 0, Random? random}) {
    if (temperature < 0) {
      throw ArgumentError.value(
          temperature, 'temperature', 'must be 0 or more');
    }
    final legal = legalMoves(s);
    if (legal.isEmpty) {
      throw StateError('No legal moves');
    }
    final (raw, _) = forward(encode(s));
    final logits = [
      for (var k = 0; k < raw.length; k++)
        legal.contains(decodeMove(s, k)) ? raw[k] : double.negativeInfinity,
    ];

    var best = 0;
    for (var k = 1; k < logits.length; k++) {
      if (logits[k] > logits[best]) best = k;
    }
    if (temperature == 0) {
      return decodeMove(s, best);
    }

    // Subtracting the largest logit keeps exp() from overflowing.
    final weights = [
      for (final logit in logits)
        logit == double.negativeInfinity
            ? 0.0
            : exp((logit - logits[best]) / temperature),
    ];
    var left =
        (random ?? Random()).nextDouble() * weights.reduce((a, b) => a + b);
    for (var k = 0; k < weights.length; k++) {
      left -= weights[k];
      if (left < 0) return decodeMove(s, k);
    }
    return decodeMove(s, best); // only reached through rounding
  }

  @override
  int chooseMove(GameState state) => pickMove(state);

  static List<double> _relu(List<double> values) =>
      [for (final v in values) v > 0 ? v : 0.0];
}

/// Reads and validates the weights asset. Throws if it is missing or invalid;
/// LocalAiService then keeps Master on minimax.
Future<Network> loadNetworkAsset({
  Future<String> Function(String path)? loadAsset,
}) async {
  final load = loadAsset ?? ((path) => rootBundle.loadString(path));
  final text = await load(Network.assetPath);
  // Parsed in another isolate, so the splash keeps animating.
  return compute(Network.fromJsonString, text);
}

/// weights[o][i] is the weight from input i to output o.
class _Layer {
  _Layer(this.weights, this.bias);

  factory _Layer.fromJson(
    Object? json,
    String name,
    int inputs,
    int outputs,
    String activation,
  ) {
    if (json is! Map ||
        json['name'] != name ||
        json['in'] != inputs ||
        json['out'] != outputs ||
        json['activation'] != activation) {
      throw FormatException(
          'layer $name must be $inputs to $outputs, $activation');
    }
    final rows = json['weights'];
    if (rows is! List || rows.length != outputs) {
      throw FormatException('layer $name needs $outputs rows of weights');
    }
    return _Layer(
      [for (final row in rows) _numbers(row, inputs, name)],
      _numbers(json['bias'], outputs, name),
    );
  }

  final List<List<double>> weights;
  final List<double> bias;

  static List<double> _numbers(Object? json, int length, String layer) {
    if (json is! List || json.length != length || json.any((v) => v is! num)) {
      throw FormatException('layer $layer needs lists of $length numbers');
    }
    return [for (final v in json) (v as num).toDouble()];
  }

  List<double> apply(List<double> x) {
    final result = List<double>.filled(bias.length, 0);
    for (var o = 0; o < bias.length; o++) {
      final row = weights[o];
      var sum = bias[o];
      for (var i = 0; i < x.length; i++) {
        sum += row[i] * x[i];
      }
      result[o] = sum;
    }
    return result;
  }
}

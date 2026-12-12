import 'dart:math';

import 'package:flutter/material.dart';
import 'package:gebeta/ai/minimax.dart';
import 'package:gebeta/engine/game_state.dart';
import 'package:gebeta/engine/rules.dart';
import 'package:gebeta/engine/turn.dart';

/// Times the minimax search on a real phone (A1-05). Not part of the app.
/// Run it in RELEASE mode: debug mode is many times slower and proves nothing.
///   flutter run --release -t lib/ai/speed_check_main.dart
/// The screen shows, for depth 4 and depth 8, the average and the slowest time
/// of one move over the same positions every time (random games, fixed seed).
void main() {
  runApp(const MaterialApp(debugShowCheckedModeBanner: false, home: _Speed()));
}

class _Speed extends StatefulWidget {
  const _Speed();

  @override
  State<_Speed> createState() => _SpeedState();
}

class _SpeedState extends State<_Speed> {
  String _text = 'Press Start';
  bool _running = false;

  /// Positions from random games, one in every 4 turns, at most [count].
  List<GameState> _positions(int count) {
    final random = Random(2026);
    final positions = <GameState>[];
    var game = 0;
    while (positions.length < count) {
      var state = newGame(firstPlayer: game++ % 2);
      while (!isGameOver(state) && positions.length < count) {
        if (state.turns % 4 == 0 && legalMoves(state).length > 1) {
          positions.add(state);
        }
        final moves = legalMoves(state);
        state = applyMove(state, moves[random.nextInt(moves.length)]).state;
      }
    }
    return positions;
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _text = 'Measuring...';
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final positions = _positions(60);
    final out = StringBuffer('${positions.length} positions\n');
    for (final depth in [4, 8]) {
      final random = Random(1);
      final times = <double>[];
      minimaxSteps = 0;
      for (final state in positions) {
        final watch = Stopwatch()..start();
        minimaxMove(state, depth, random);
        watch.stop();
        times.add(watch.elapsedMicroseconds / 1000);
      }
      times.sort();
      final average = times.reduce((a, b) => a + b) / times.length;
      final median = times[times.length ~/ 2];
      out.writeln('depth $depth: average ${average.toStringAsFixed(1)} ms, '
          'median ${median.toStringAsFixed(1)} ms, '
          'slowest ${times.last.toStringAsFixed(1)} ms, '
          '${(minimaxSteps / times.length).round()} steps per move');
      setState(() => _text = '$out');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    out.write('target: depth 8 under 50 ms');
    setState(() {
      _text = '$out';
      _running = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(_text, style: const TextStyle(fontSize: 18)),
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: _running ? null : _run,
                child: const Text('Start'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

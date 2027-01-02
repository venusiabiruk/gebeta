import 'dart:math';
import 'package:gebeta/ai/greedy.dart';
// ignore: deprecated_member_use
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
  /// Every position in the first 4 turns.
  List<GameState> _openings() {
    var level = [newGame(firstPlayer: 0)];
    final all = <GameState>[];
    for (var turn = 0; turn < 4; turn++) {
      all.addAll(level);
      level = [
        for (final state in level)
          for (final move in legalMoves(state)) applyMove(state, move).state,
      ];
    }
    return all.where((s) => legalMoves(s).length > 1).toList();
  }

  /// Positions from turns 8 to 40 of random games.
  List<GameState> _midGames(int count) {
    final random = Random(2026);
    final positions = <GameState>[];
    while (positions.length < count) {
      var state = newGame(firstPlayer: 0);
      while (
          !isGameOver(state) && state.turns <= 40 && positions.length < count) {
        if (state.turns >= 8 && legalMoves(state).length > 1) {
          positions.add(state);
        }
        final moves = legalMoves(state);
        state = applyMove(state, moves[random.nextInt(moves.length)]).state;
      }
    }
    return positions;
  }

  double _slowest(List<GameState> positions, void Function(GameState) move) {
    var worst = 0.0;
    for (final state in positions) {
      final watch = Stopwatch()..start();
      move(state);
      watch.stop();
      worst = max(worst, watch.elapsedMicroseconds / 1000);
    }
    return worst;
  }

  Future<void> _run() async {
    setState(() {
      _running = true;
      _text = 'Measuring...';
    });
    await Future<void>.delayed(const Duration(milliseconds: 100));
    final openings = _openings();
    final midGames = _midGames(300);
    final random = Random(1);
    final levels = <String, void Function(GameState)>{
      'Novice (greedy)': (s) => greedyMove(s, random),
      'Amateur (depth 4)': (s) => minimaxMove(s, 4, random),
      'Master (depth 8)': (s) => minimaxMove(s, 8, random),
    };
    final out = StringBuffer('Slowest move\n');
    for (final entry in levels.entries) {
      final opening = _slowest(openings, entry.value);
      final mid = _slowest(midGames, entry.value);
      out.writeln('${entry.key}: opening ${opening.toStringAsFixed(1)} ms, '
          'mid-game ${mid.toStringAsFixed(1)} ms');
      setState(() => _text = '$out');
      await Future<void>.delayed(const Duration(milliseconds: 50));
    }
    setState(() => _running = false);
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

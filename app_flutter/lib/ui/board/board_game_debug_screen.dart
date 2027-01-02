import 'dart:async';
import 'dart:math' as math;

import 'package:flame/game.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import '../../engine/events.dart';
import '../../engine/game_state.dart';
import '../../engine/rules.dart';
import '../../engine/turn.dart';
import 'board_game.dart';
import 'board_palette.dart';

/// A developer screen for watching the Flame board (U1-04, U1-05). Not part of
/// the app. Run it with
///   flutter run -t lib/ui/board/board_game_debug_main.dart -d linux
///
/// It plays real turns of the real engine: "Play a move" picks a random legal
/// move, asks applyMove for its events, and the board animates them.
class BoardGameDebugScreen extends StatefulWidget {
  const BoardGameDebugScreen({super.key});

  @override
  State<BoardGameDebugScreen> createState() => _BoardGameDebugScreenState();
}

class _BoardGameDebugScreenState extends State<BoardGameDebugScreen> {
  final BoardGame _game = BoardGame();
  final math.Random _random = math.Random(7);
  Timer? _autoTimer;

  // The position in the mockup: the top row (holes 11 to 6) shows 0 2 1 0 3 4,
  // the bottom row (holes 0 to 5) shows 2 0 4 3 1 5, the pits hold 9 and 14.
  static final GameState _mockup = GameState(
    holes: [2, 0, 4, 3, 1, 5, 4, 3, 0, 1, 2, 0],
    pits: [9, 14],
    player: 0,
  );

  // Spec example 3: player 0 plays hole 3 and captures 2 seeds.
  static final GameState _example3 = GameState(
    holes: [0, 0, 0, 1, 0, 2, 3, 2, 5, 0, 0, 4],
    pits: [0, 0],
    player: 0,
  );

  GameState _state = newGame();
  int? _landing;
  bool _playing = false;
  bool _auto = false;
  bool _rings = true;
  bool _light = false;
  bool _flip = false;
  double _scale = 1.0;
  String _log = 'Press "Play a move" or turn on "Auto play".';

  @override
  void initState() {
    super.initState();
    _showAtRest();
  }

  @override
  void dispose() {
    _autoTimer?.cancel();
    super.dispose();
  }

  /// Shows [_state] at rest, with the rings of the player to move.
  void _showAtRest() {
    final legal = isGameOver(_state) ? <int>[] : legalMoves(_state);
    _game
      ..palette = _light ? BoardPalette.lightWood : BoardPalette.darkWood
      ..flip = _flip
      ..showPosition(
        holes: _state.holes,
        pits: _state.pits,
        tappable: _rings ? legal.toSet() : <int>{},
        landing: _landing,
      );
  }

  void _setPosition(GameState state) {
    _autoTimer?.cancel();
    setState(() {
      _state = state;
      _landing = null;
      _playing = false;
      _log = 'Showing a position.';
    });
    _showAtRest();
  }

  void _play(GameState from, int hole) {
    final result = applyMove(from, hole);
    final lifts = result.events.whereType<LiftEvent>().length;
    final sows = result.events.whereType<SowEvent>().length;
    setState(() {
      _state = from;
      _landing = null;
      _playing = true;
      _log =
          'Player ${from.player} plays hole $hole: $lifts lift(s), $sows seed(s) sown.';
    });
    _game.playTurn(
      from: from,
      events: result.events,
      durationScale: _scale,
      onEventStarted: (event) => debugPrint('event started: $event'),
      onDone: () {
        setState(() {
          _state = result.state;
          _landing = _game.landing;
          _playing = false;
        });
        _showAtRest();
        _scheduleAuto();
      },
      onError: (error) {
        setState(() {
          _state = result.state;
          _landing = null;
          _playing = false;
          _log = 'The board could not play the events: $error';
        });
        _showAtRest();
      },
    );
  }

  void _playRandomMove() {
    if (_playing) return;
    if (isGameOver(_state)) {
      setState(() => _log = 'Game over: pits ${finalPits(_state)}.');
      return;
    }
    final moves = legalMoves(_state);
    _play(_state, moves[_random.nextInt(moves.length)]);
  }

  void _scheduleAuto() {
    _autoTimer?.cancel();
    if (_auto && !isGameOver(_state)) {
      _autoTimer = Timer(const Duration(milliseconds: 500), _playRandomMove);
    }
  }

  @override
  Widget build(BuildContext context) {
    final seeds = _state.holes.fold<int>(0, (a, b) => a + b) +
        _state.pits[0] +
        _state.pits[1];
    return Scaffold(
      backgroundColor: const Color(0xFF2B1406),
      appBar: AppBar(title: const Text('Flame board debug screen')),
      body: Column(
        children: [
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: AspectRatio(
                  aspectRatio: 844 / 330,
                  child: GameWidget(game: _game),
                ),
              ),
            ),
          ),
          Text(
            'Turn ${_state.turns} · player ${_state.player} to move · '
            '$seeds seeds in play',
            style: const TextStyle(color: Colors.white70),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            child: Text(
              _log,
              style: const TextStyle(color: Colors.white),
              textAlign: TextAlign.center,
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ElevatedButton(
                  onPressed: _playing ? null : _playRandomMove,
                  child: const Text('Play a move'),
                ),
                ElevatedButton(
                  onPressed: _playing ? _game.skipTurn : null,
                  child: const Text('Skip'),
                ),
                ElevatedButton(
                  onPressed: _playing
                      ? null
                      : () {
                          _setPosition(_example3);
                          _play(_example3, 3);
                        },
                  child: const Text('Example 3 (a capture)'),
                ),
                ElevatedButton(
                  onPressed: _playing
                      ? null
                      : () {
                          final start = newGame();
                          _setPosition(start);
                          _play(start, 2);
                        },
                  child: const Text('Example 1 (4 relays)'),
                ),
                ElevatedButton(
                  onPressed: () => _setPosition(newGame()),
                  child: const Text('New game'),
                ),
                ElevatedButton(
                  onPressed: () => _setPosition(_mockup),
                  child: const Text('Mockup position'),
                ),
                for (final (label, scale) in [
                  ('Slow', 1.6),
                  ('Normal', 1.0),
                  ('Fast', 0.6),
                ])
                  ChoiceChip(
                    label: Text(label),
                    selected: _scale == scale,
                    onSelected: (_) => setState(() => _scale = scale),
                  ),
                FilterChip(
                  label: const Text('Auto play'),
                  selected: _auto,
                  onSelected: (v) {
                    setState(() => _auto = v);
                    if (v) {
                      _playRandomMove();
                    } else {
                      _autoTimer?.cancel();
                    }
                  },
                ),
                FilterChip(
                  label: const Text('Rings on legal holes'),
                  selected: _rings,
                  onSelected: (v) {
                    setState(() => _rings = v);
                    if (!_playing) _showAtRest();
                  },
                ),
                FilterChip(
                  label: const Text('Light wood'),
                  selected: _light,
                  onSelected: (v) {
                    setState(() => _light = v);
                    _game.palette =
                        v ? BoardPalette.lightWood : BoardPalette.darkWood;
                  },
                ),
                FilterChip(
                  label: const Text('Flip'),
                  selected: _flip,
                  onSelected: (v) {
                    setState(() => _flip = v);
                    _game.flip = v;
                  },
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

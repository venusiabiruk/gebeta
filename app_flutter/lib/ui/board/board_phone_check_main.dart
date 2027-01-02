import 'package:flame/game.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../engine/game_state.dart';
import '../../engine/turn.dart';
import 'board_game.dart';
import 'board_palette.dart';

/// A full-screen board for checking the look on a phone (U1-04). Not part of
/// the app. Hole 0 holds 40 seeds. Tap to play a turn (in turn: the 40-seed
/// relay, then a capture). Long press to switch between dark and light wood.
///   flutter run -t lib/ui/board/board_phone_check_main.dart
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations(const [
    DeviceOrientation.landscapeLeft,
    DeviceOrientation.landscapeRight,
  ]);
  await SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(
    const MaterialApp(debugShowCheckedModeBanner: false, home: _Check()),
  );
}

class _Check extends StatefulWidget {
  const _Check();

  @override
  State<_Check> createState() => _CheckState();
}

class _CheckState extends State<_Check> {
  final BoardGame _game = BoardGame();
  bool _light = false;
  int _taps = 0;

  // 48 seeds, 40 of them in hole 0.
  static final GameState _relay = GameState(
    holes: [40, 1, 1, 1, 0, 1, 0, 1, 1, 1, 1, 0],
    pits: [0, 0],
    player: 0,
  );

  // Spec example 3: player 0 plays hole 3 and captures 2 seeds.
  static final GameState _capture = GameState(
    holes: [0, 0, 0, 1, 0, 2, 3, 2, 5, 0, 0, 4],
    pits: [0, 0],
    player: 0,
  );

  void _play() {
    if (_game.isPlaying) return;
    final first = _taps++ % 2 == 0;
    final from = first ? _relay : _capture;
    final result = applyMove(from, first ? 0 : 3);
    debugPrint('Playing ${result.events.length} events');
    _game.playTurn(
      from: from,
      events: result.events,
      onDone: () => _game.showPosition(
        holes: result.state.holes,
        pits: result.state.pits,
        tappable: {0, 1, 3, 5},
        landing: _game.landing,
      ),
    );
  }

  @override
  void initState() {
    super.initState();
    _show();
  }

  void _show() {
    _game
      ..palette = _light ? BoardPalette.lightWood : BoardPalette.darkWood
      ..showPosition(
        holes: const [40, 1, 0, 1, 0, 1, 0, 0, 1, 0, 0, 0],
        pits: const [3, 1],
        tappable: {0, 1, 3, 5}, // gold rings with a pulse
        landing: 8, // the rotating dashed ring
      );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2B1406),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _play,
        onLongPress: () {
          _light = !_light;
          _show();
        },
        child: Center(
          child: AspectRatio(
            aspectRatio: 844 / 330,
            child: IgnorePointer(child: GameWidget(game: _game)),
          ),
        ),
      ),
    );
  }
}

import 'package:flame/game.dart';
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'board_game.dart';

/// A board for checking CPU use on a phone (NFR-10). Not part of the app.
/// Tap to switch between a board with glowing holes (the game loop runs) and
/// an idle board (the game loop stops).
///   flutter run --profile -t lib/ui/board/board_idle_check_main.dart
void main() {
  WidgetsFlutterBinding.ensureInitialized();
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
  bool _glowing = true;

  @override
  void initState() {
    super.initState();
    _show();
  }

  void _show() {
    _game.showPosition(
      holes: const [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4],
      pits: const [0, 0],
      tappable: _glowing ? {0, 1, 2, 3, 4, 5} : <int>{},
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF2B1406),
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {
          setState(() => _glowing = !_glowing);
          _show();
        },
        child: Column(
          children: [
            const SizedBox(height: 40),
            Text(
              _glowing
                  ? 'Glowing holes: the game loop runs'
                  : 'Idle: the game loop is stopped',
              style: const TextStyle(color: Colors.white, fontSize: 18),
            ),
            Expanded(
              child: Center(
                child: AspectRatio(
                  aspectRatio: 844 / 330,
                  child: IgnorePointer(child: GameWidget(game: _game)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

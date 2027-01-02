import 'dart:math';

// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../engine/engine.dart';
import '../../services/sound_service.dart';
import '../../state/game_ui_state.dart';
import '../../state/providers.dart';
import 'palette.dart';
import 'routes.dart';
import 'widgets.dart';

/// End of game: who won, the final pit totals, play again or go home.
/// The controller has already recorded the result in StatsStore.
class ResultScreen extends ConsumerStatefulWidget {
  const ResultScreen({super.key});

  @override
  ConsumerState<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends ConsumerState<ResultScreen> {
  // The finished game, read once. Play Again changes the controller while this
  // screen is still sliding away, and the screen must not change with it.
  late final GameUiState _ui;

  // Kept in a field because ref cannot be used in dispose.
  late final SoundService _sound;

  @override
  void initState() {
    super.initState();
    _ui = ref.read(gameControllerProvider);
    _sound = ref.read(soundServiceProvider);
    _playResultSound();
  }

  @override
  void dispose() {
    _sound.holdMusic(false);
    super.dispose();
  }

  /// No music on this screen, only the win, lose or draw sound.
  void _playResultSound() {
    final result = _ui.result;
    if (result == null) return;
    final lost = _ui.config?.mode == GameMode.vsAi && result != _ui.humanPlayer;
    _sound.holdMusic(true);
    if (result == draw) {
      _sound.play(SoundEffect.draw);
    } else {
      _sound.play(lost ? SoundEffect.lose : SoundEffect.win);
    }
  }

  void _playAgain() {
    final config = _ui.config;
    if (config == null) return;
    // Same settings. The first-move setting decides who starts.
    ref.read(gameControllerProvider.notifier).startGame(config);
    Navigator.of(context).pushReplacementNamed(Routes.game);
  }

  void _goHome() {
    Navigator.of(context)
        .pushNamedAndRemoveUntil(Routes.home, (route) => false);
  }

  @override
  Widget build(BuildContext context) {
    final result = _ui.result;
    final pits = _ui.finalPits;
    final config = _ui.config;

    if (result == null || pits == null || config == null) {
      return _noResult();
    }

    final vsAi = config.mode == GameMode.vsAi;
    // Against the computer only the player's win is celebrated.
    final celebrate = result != draw && (!vsAi || result == _ui.humanPlayer);

    // Against the computer "You" comes first, whichever side you played.
    final first = vsAi ? (_ui.humanPlayer ?? 0) : 0;

    return PopScope(
      canPop: false, // the Android back button goes home
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _goHome();
      },
      child: Scaffold(
        body: WoodBackground(
          child: Stack(
            children: [
              if (celebrate && !reduceMotion(context))
                const Positioned.fill(
                  child: IgnorePointer(
                    child: _FallingSeeds(key: ValueKey('falling-seeds')),
                  ),
                ),
              Center(
                // Shrinks on very small phones instead of overflowing.
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _title(result),
                        style: Theme.of(context)
                            .textTheme
                            .displayLarge
                            ?.copyWith(fontSize: 64, color: GebetaColors.gold),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _subtitle(result),
                        style: const TextStyle(fontSize: 19),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          _card(first, pits, result),
                          const SizedBox(width: 18),
                          _card(1 - first, pits, result),
                        ],
                      ),
                      const SizedBox(height: 18),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            width: 180,
                            child: GButton(
                              vsAi ? 'Play Again' : 'Rematch',
                              primary: true,
                              onPressed: _playAgain,
                            ),
                          ),
                          const SizedBox(width: 14),
                          SizedBox(
                            width: 140,
                            child: GButton('Home', onPressed: _goHome),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _noResult() {
    return Scaffold(
      body: WoodBackground(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('No finished game', style: TextStyle(fontSize: 20)),
              const SizedBox(height: 16),
              SizedBox(
                width: 180,
                child: GButton('Home', primary: true, onPressed: _goHome),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _title(int result) {
    if (result == draw) return "It's a draw";
    if (_ui.config?.mode == GameMode.vsAi) {
      return result == _ui.humanPlayer ? 'You won!' : 'You lost';
    }
    return '${_nameOf(result)} wins!';
  }

  String _subtitle(int result) {
    final level = _ui.config?.level;
    if (_ui.config?.mode != GameMode.vsAi || level == null) {
      return result == draw ? 'An even match.' : 'Well played, both of you.';
    }
    final name = '${level.name[0].toUpperCase()}${level.name.substring(1)}';
    if (result == draw) return 'Evenly matched with $name.';
    if (result == _ui.humanPlayer) return 'A great game against $name.';
    return '$name was stronger this time.';
  }

  String _nameOf(int player) {
    if (_ui.config?.mode == GameMode.vsAi) {
      return player == _ui.humanPlayer ? 'You' : 'Computer';
    }
    return player == 0 ? 'Player 1' : 'Player 2';
  }

  /// One player's final pit total. The winner's card is gold.
  Widget _card(int player, List<int> pits, int result) {
    final won = player == result;
    return SizedBox(
      width: 200,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: GebetaColors.panel,
          borderRadius: BorderRadius.circular(22),
          border: Border.all(
            color: won ? GebetaColors.gold : const Color(0x99FFC878),
            width: won ? 3 : 2,
          ),
        ),
        child: Column(
          children: [
            Text(_nameOf(player), style: const TextStyle(fontSize: 16)),
            Text(
              '${pits[player]}',
              style: Theme.of(context).textTheme.displayLarge?.copyWith(
                    fontSize: 54,
                    color: won ? GebetaColors.gold : GebetaColors.cream,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Seeds that fall down the screen once.
class _FallingSeeds extends StatefulWidget {
  const _FallingSeeds({super.key});

  @override
  State<_FallingSeeds> createState() => _FallingSeedsState();
}

class _FallingSeedsState extends State<_FallingSeeds>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 3500),
    )..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(painter: _SeedPainter(_controller));
  }
}

class _SeedPainter extends CustomPainter {
  _SeedPainter(this.progress) : super(repaint: progress);

  final Animation<double> progress;

  static const List<Color> _colors = [
    GebetaColors.gold,
    GebetaColors.cream,
    GebetaColors.woodLight,
  ];

  @override
  void paint(Canvas canvas, Size size) {
    // The same starting number gives the same seeds on every frame.
    final random = Random(7);
    final paint = Paint();
    for (var i = 0; i < 48; i++) {
      final x = random.nextDouble() * size.width;
      final delay = random.nextDouble() * 0.4;
      final radius = 4 + random.nextDouble() * 4;
      final t = ((progress.value - delay) / 0.6).clamp(0.0, 1.0);
      if (t <= 0 || t >= 1) continue; // not started yet, or already gone
      final y = -20 + (size.height + 40) * t * t; // t * t: speeds up
      paint.color = _colors[i % _colors.length];
      canvas.drawOval(
        Rect.fromCenter(
          center: Offset(x, y),
          width: radius * 2,
          height: radius * 2.6,
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_SeedPainter oldDelegate) => false;
}

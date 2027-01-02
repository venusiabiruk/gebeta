import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../engine/engine.dart';
import '../../services/settings_store.dart';
import '../../services/sound_service.dart';
import '../../state/game_ui_state.dart';
import '../../state/providers.dart';
import '../../state/settings_state.dart';
import '../board/board_view.dart';
import 'palette.dart';
import 'pause_overlay.dart';
import 'routes.dart';
import 'shrink_to_fit.dart';
import 'widgets.dart';

/// The game: the board in the middle, controls on top, pit totals underneath.
class GameScreen extends ConsumerStatefulWidget {
  const GameScreen({super.key});

  @override
  ConsumerState<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends ConsumerState<GameScreen> {
  // Lets the Skip animation button reach into the board.
  final BoardViewController _board = BoardViewController();
    @override
  void initState() {
    super.initState();
    // Resume can open a game that is already over (the app was closed during
    // the last move). The listener in build only sees changes, so check here.
    if (ref.read(gameControllerProvider).phase == Phase.gameOver) {
      _showResultSoon();
    }
  }

  /// Back button: ask first, then abandon the game and go home.
  Future<void> _confirmLeave() async {
    final leave = await showLeaveGameDialog(context);
    if (leave != true || !mounted) return;
    ref.read(gameControllerProvider.notifier).abandonGame();
    Navigator.of(context)
        .pushNamedAndRemoveUntil(Routes.home, (route) => false);
  }

  /// Pause: the controller ignores taps while the menu is open.
  Future<void> _pause() async {
    final controller = ref.read(gameControllerProvider.notifier);

    controller.setPaused(true);

    try {
      await showPauseOverlay(context, ref);
    } finally {
      if (mounted) {
        controller.setPaused(false);
      }
    }
  }

  /// Show the result a moment after the last move, so the player sees it.
  Future<void> _showResultSoon() async {
    await Future<void>.delayed(const Duration(milliseconds: 900));
    if (!mounted) return;
    if (ref.read(gameControllerProvider).phase != Phase.gameOver) return;
    Navigator.of(context).pushReplacementNamed(Routes.result);
  }

  /// The sound service may still be a stub, so a failure only prints a message.
  void _playSound(GameEvent event) {
    try {
      ref.read(soundServiceProvider).onEvent(event);
    } catch (e) {
      debugPrint('Sound failed: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final ui = ref.watch(gameControllerProvider);
    final settings = ref.watch(settingsProvider);

    ref.listen<GameUiState>(gameControllerProvider, (previous, next) {
      if (previous?.phase != Phase.gameOver && next.phase == Phase.gameOver) {
        _showResultSoon();
      }
    });

    return PopScope(
      canPop: false, // the Android back button asks first too
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmLeave();
      },
      child: Scaffold(
        body: WoodBackground(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: ui.phase == Phase.idle
                ? _noGame()
                : Column(
                    children: [
                      _topBar(settings),
                      Expanded(child: _boardArea(ui, settings)),
                      _bottomBar(ui),
                    ],
                  ),
          ),
        ),
      ),
    );
  }

  Widget _noGame() {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('No game is running', style: TextStyle(fontSize: 20)),
          const SizedBox(height: 16),
          SizedBox(
            width: 180,
            child: GButton(
              'Home',
              primary: true,
              onPressed: () => Navigator.of(context)
                  .pushNamedAndRemoveUntil(Routes.home, (route) => false),
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(SettingsValues settings) {
    final settingsNotifier = ref.read(settingsProvider.notifier);
    // Bar text grows with the phone's text size only up to 1.3, and the middle
    // part shrinks when it does not fit (NFR-09).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: SizedBox(
        height: 52,
        child: Row(
          children: [
            IconButton(
              tooltip: 'Back',
              onPressed: _confirmLeave,
              icon: const Icon(Icons.arrow_back),
            ),
            Expanded(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SegmentedButton<AnimationSpeed>(
                      showSelectedIcon: false,
                      style: const ButtonStyle(
                        visualDensity: VisualDensity(horizontal: -2),
                      ),
                      segments: const [
                        ButtonSegment<AnimationSpeed>(
                          value: AnimationSpeed.slow,
                          label: Text('Slow'),
                        ),
                        ButtonSegment<AnimationSpeed>(
                          value: AnimationSpeed.normal,
                          label: Text('Normal'),
                        ),
                        ButtonSegment<AnimationSpeed>(
                          value: AnimationSpeed.fast,
                          label: Text('Fast'),
                        ),
                      ],
                      selected: {settings.speed},
                      onSelectionChanged: (choice) =>
                          settingsNotifier.setSpeed(choice.first),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: GebetaColors.cream,
                        side: const BorderSide(
                            color: GebetaColors.gold, width: 2),
                        shape: const StadiumBorder(),
                      ),
                      onPressed: _board.skip,
                      child: const Text('Skip animation'),
                    ),
                  ],
                ),
              ),
            ),
            IconButton(
              tooltip: 'Pause',
              onPressed: _pause,
              icon: const Icon(Icons.pause),
            ),
          ],
        ),
      ),
    );
  }

  Widget _boardArea(GameUiState ui, SettingsValues settings) {
    final controller = ref.read(gameControllerProvider.notifier);
    final humanTurn = ui.config?.mode == GameMode.twoPlayers ||
        ui.game.player == ui.humanPlayer;
    return BoardView(
      state: ui.game,
      inputEnabled: ui.phase == Phase.awaitingInput && !ui.paused && humanTurn,
      onHoleTap: (hole) {
        ref.read(soundServiceProvider).play(SoundEffect.tap);
        controller.onHoleTapped(hole);
      },
      events: ui.pendingEvents,
      expectedAfter: ui.pendingAfter,
      onEventsDone: controller.onEventsDone,
      onEventStarted: _playSound,
      flipForPlayerOne: ui.flipForPlayerOne,
      speed: settings.speed,
      theme: settings.board,
      controller: _board,
    );
  }

   // Player 1 owns the left pit and player 0 owns the right pit, as on the board.
  Widget _bottomBar(GameUiState ui) {
    final playing = ui.phase != Phase.gameOver;
    // Same as the top bar: text up to 1.3, and the bar shrinks when it is
    // wider than the screen (NFR-09).
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: 1.3,
      child: ShrinkToFit(
        minWidth: 760,
        child: Row(
          children: [
            _scoreCard(_nameOf(1, ui), ui.game.pits[1],
                playing && ui.game.player == 1),
            Expanded(
              child: Center(
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    color: GebetaColors.panel,
                    borderRadius: BorderRadius.circular(999),
                    border:
                        Border.all(color: const Color(0x99FFC878), width: 2),
                  ),
                  child: Text(_statusText(ui),
                      style: const TextStyle(fontSize: 16)),
                ),
              ),
            ),
            _scoreCard(_nameOf(0, ui), ui.game.pits[0],
                playing && ui.game.player == 0),
          ],
        ),
      ),
    );
  }

  String _nameOf(int player, GameUiState ui) {
    if (ui.config?.mode == GameMode.vsAi) {
      return player == ui.humanPlayer ? 'You' : 'Computer';
    }
    return player == 0 ? 'Player 1' : 'Player 2';
  }

  String _statusText(GameUiState ui) {
    if (ui.phase == Phase.gameOver) return 'Game over';
    if (ui.paused) return 'Paused';
    if (ui.phase == Phase.aiThinking) return 'Computer is thinking...';
    if (ui.phase == Phase.animating) return 'Sowing...';
    if (ui.config?.mode == GameMode.vsAi)
      return 'Your turn: tap a glowing hole';
    return '${_nameOf(ui.game.player, ui)}: tap a glowing hole';
  }

  Widget _scoreCard(String name, int pit, bool active) {
    return SizedBox(
      width: 200,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: GebetaColors.panel,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: active ? GebetaColors.gold : const Color(0x99FFC878),
            width: active ? 3 : 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(name, style: const TextStyle(fontSize: 13)),
            Text(
              '$pit',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontSize: 28,
                    color: GebetaColors.gold,
                  ),
            ),
          ],
        ),
      ),
    );
  }
}

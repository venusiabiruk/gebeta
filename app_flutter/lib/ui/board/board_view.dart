import 'dart:async';

import 'package:flame/game.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../engine/events.dart';
import '../../engine/game_state.dart';
import '../../engine/rules.dart';
import '../../services/settings_store.dart';
import 'board_game.dart';
import 'board_palette.dart';
import 'layout.dart';

/// Lets the Skip animation button reach into the board.
class BoardViewController {
  VoidCallback? _skip;

  void skip() {
    _skip?.call();
  }
}

/// The Gebeta board (guide, section 8, "The board"; U1-05).
///
/// It draws the position [state] with the Flame board ([BoardGame]):
///  * [events] non-null: the events of one turn are played once, starting from
///    [state]; then [onEventsDone] is called. The parent then sets [state] to
///    the after-state and [events] to null.
///  * [events] null: [state] is shown at once, with no animation (a saved game
///    that was loaded, for example).
///  * Taps are ignored while events play, except that a tap on the board skips
///    to the end of the turn.
///  * When [inputEnabled], only the legal holes glow and react to a tap.
///  * After the last event the board is compared with [expectedAfter]; when
///    they differ an error is logged and the board snaps to [expectedAfter],
///    so an animation bug can never mislead the player.
class BoardView extends StatefulWidget {
  const BoardView({
    super.key,
    required this.state,
    required this.inputEnabled,
    required this.onHoleTap,
    this.events,
    this.expectedAfter,
    this.onEventsDone,
    this.onEventStarted,
    this.flipForPlayerOne = false,
    this.speed = AnimationSpeed.normal,
    this.theme = BoardTheme.darkWood,
    this.controller,
  });

  /// The position drawn at rest, and the start of [events].
  final GameState state;

  /// false: taps are ignored and no hole is highlighted.
  final bool inputEnabled;

  /// Called with the hole number when the player taps a legal hole.
  final void Function(int hole) onHoleTap;

  /// The events of one turn to animate, starting from [state].
  final List<GameEvent>? events;

  /// The board must end in this position; if not, it snaps to it.
  final GameState? expectedAfter;

  /// Called once after the last event.
  final VoidCallback? onEventsDone;

  /// Called before each event animates (the sound service listens to it).
  final void Function(GameEvent event)? onEventStarted;

  /// Rotate the whole board 180 degrees so that player 1 sits at the bottom.
  final bool flipForPlayerOne;
  final AnimationSpeed speed;
  final BoardTheme theme;
  final BoardViewController? controller;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  late final BoardGame _game;

  // The dashed ring on the hole where the last seed landed stays while the
  // position it belongs to stays on screen.
  int? _landing;
  List<int>? _landingHoles;
  bool _awaitRest = false;

  @override
  void initState() {
    super.initState();
    _game = BoardGame(palette: _palette(), flip: widget.flipForPlayerOne);
    widget.controller?._skip = _game.skipTurn;
    _sync(playNew: true);
  }

  @override
  void didUpdateWidget(BoardView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller?._skip = null;
      widget.controller?._skip = _game.skipTurn;
    }
    _game
      ..palette = _palette()
      ..flip = widget.flipForPlayerOne;
    _sync(playNew: !identical(widget.events, oldWidget.events));
  }

  @override
  void dispose() {
    widget.controller?._skip = null;
    super.dispose();
  }

  BoardPalette _palette() => widget.theme == BoardTheme.lightWood
      ? BoardPalette.lightWood
      : BoardPalette.darkWood;

  double get _durationScale => switch (widget.speed) {
        AnimationSpeed.slow => 1.6,
        AnimationSpeed.normal => 1.0,
        AnimationSpeed.fast => 0.6,
      };

  void _sync({required bool playNew}) {
    if (widget.events != null) {
      if (playNew) _play(widget.events!);
      return; // a turn is playing: do not touch the board
    }
    _showRest();
  }

  void _showRest() {
    final state = widget.state;
    if (_awaitRest) {
      _landingHoles = state.holes;
      _awaitRest = false;
    }
    int? landing;
    if (_landingHoles != null) {
      if (listEquals(_landingHoles, state.holes)) {
        landing = _landing;
      } else {
        _landingHoles = null;
      }
    }
    _game.showPosition(
      holes: state.holes,
      pits: state.pits,
      tappable: _tappable(),
      landing: landing,
    );
  }

  /// Only the legal holes, and only when the player may move.
  Set<int> _tappable() {
    if (!widget.inputEnabled || widget.events != null) return <int>{};
    return legalMoves(widget.state).toSet();
  }

  void _play(List<GameEvent> events) {
    _landingHoles = null;
    _game.playTurn(
      from: widget.state,
      events: events,
      durationScale: _durationScale,
      onEventStarted: widget.onEventStarted,
      onDone: () => _finished(events),
      onError: (error) {
        debugPrint('BoardView: the animation failed: $error');
        _snapToTruth();
        _finished(events, checked: true);
      },
    );
  }

  /// Shows the true position (expectedAfter, or the start if unknown).
  void _snapToTruth() {
    final truth = widget.expectedAfter ?? widget.state;
    _game.showPosition(holes: truth.holes, pits: truth.pits);
  }

  void _finished(List<GameEvent> events, {bool checked = false}) {
    final expected = widget.expectedAfter;
    if (!checked && expected != null) {
      if (!listEquals(_game.holeCounts, expected.holes) ||
          !listEquals(_game.pitCounts, expected.pits)) {
        debugPrint(
          'BoardView: the board ended in ${_game.holeCounts} / '
          '${_game.pitCounts} but expected ${expected.holes} / '
          '${expected.pits}. Snapping to the expected position.',
        );
        _game.showPosition(holes: expected.holes, pits: expected.pits);
      }
    }
    _landing = _game.landing;
    _awaitRest = true;
    // Never call the parent while Flutter is building or the game is updating.
    scheduleMicrotask(() {
      if (!mounted || !identical(widget.events, events)) return;
      widget.onEventsDone?.call();
    });
  }

  @override
  Widget build(BuildContext context) {
    final playing = widget.events != null;
    final tappable = _tappable();
    return Center(
      child: AspectRatio(
        aspectRatio: designSize.width / 330,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = Size(constraints.maxWidth, constraints.maxHeight);
            final radius = holeRadius(size);
            return GestureDetector(
              behavior: HitTestBehavior.translucent,
              // A tap while a turn plays skips to its end.
              onTap: playing ? _game.skipTurn : null,
              child: Stack(
                children: [
                  Positioned.fill(child: GameWidget(game: _game)),
                  for (final hole in tappable)
                    Positioned(
                      left: holeCenter(
                            hole,
                            size,
                            flip: widget.flipForPlayerOne,
                          ).dx -
                          radius,
                      top: holeCenter(
                            hole,
                            size,
                            flip: widget.flipForPlayerOne,
                          ).dy -
                          radius,
                      width: radius * 2,
                      height: radius * 2,
                      child: GestureDetector(
                        key: ValueKey('hole-$hole'),
                        behavior: HitTestBehavior.opaque,
                        onTap: () => widget.onHoleTap(hole),
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

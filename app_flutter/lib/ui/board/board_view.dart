import 'package:flame/game.dart';
import 'package:flutter/material.dart';

import '../../engine/events.dart';
import '../../engine/game_state.dart';
import '../../engine/rules.dart';
import 'board_game.dart';
import 'board_model.dart';
import 'board_palette.dart';
import 'layout.dart';
import 'static_board.dart';

/// Width over height of the board. The board is drawn in the biggest box of this
/// shape that fits in the space it is given, centered.
const double boardAspect = 844 / 330;

/// The Gebeta board (guide, section 8, "The board").
///
/// It shows [state] and, when [events] is given, plays that turn once and then
/// calls [onEventsDone]; the parent then sets [state] to the position after the
/// turn and [events] to null. A change of [state] while [events] is null jumps
/// to the new position with no animation (for example a saved game loaded).
///
/// It never lets an animation bug mislead the player: after the last event the
/// board is compared with [expectedAfter], and on a difference it logs an error
/// and shows [expectedAfter]. [onEventsDone] is always called, so the game
/// cannot hang.
///
/// Taps: while events play, hole taps are ignored and a tap anywhere skips to
/// the end of the turn. At rest, when [inputEnabled], the holes of
/// legalMoves(state) have a ring and only they call [onHoleTap].
///
/// With reduced motion (the phone's accessibility setting) the board is drawn
/// without any animation and a turn is applied at once.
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
  });

  /// The position drawn at rest, before any event.
  final GameState state;

  /// false: taps are ignored and no hole is highlighted.
  final bool inputEnabled;

  /// Called with the hole number when the player taps a legal hole.
  final void Function(int hole) onHoleTap;

  /// The events of one turn to animate, starting from [state].
  final List<GameEvent>? events;

  /// Debug check: the board must end in this position. On a difference the
  /// board logs an error and snaps to it.
  final GameState? expectedAfter;

  /// Called once after the last event (also after a skip, a snap or an error).
  final VoidCallback? onEventsDone;

  /// Called before each event animates (the sound service listens to it). The
  /// events that a skip jumps over, and all events with reduced motion, are not
  /// announced.
  final void Function(GameEvent event)? onEventStarted;

  /// Rotate the whole board 180 degrees so that player 1 sits at the bottom.
  final bool flipForPlayerOne;

  @override
  State<BoardView> createState() => _BoardViewState();
}

class _BoardViewState extends State<BoardView> {
  BoardGame? _game; // made the first time the animated board is needed
  bool _reduced = false;
  bool _started = false;

  // The position at rest, as drawn by either board.
  List<int> _holes = const [];
  List<int> _pits = const [];
  Set<int> _tappable = const {};
  int? _landing;

  /// The animated board, made the first time it is needed. It starts with the
  /// position at rest, unless a turn is about to play (playTurn shows its own
  /// first frame).
  BoardGame _ensureGame() {
    var game = _game;
    if (game == null) {
      game = BoardGame(flip: widget.flipForPlayerOne);
      _game = game;
      if (widget.events == null) {
        game.showPosition(
          holes: _holes,
          pits: _pits,
          tappable: _tappable,
          landing: _landing,
        );
      }
    }
    return game;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (!_started) {
      _started = true;
      _reduced = reduced;
      if (widget.events != null) {
        _startTurn();
      } else {
        _applyRest(keepLanding: false);
      }
    } else if (reduced != _reduced) {
      _reduced = reduced;
      // Whatever was playing ends now; then draw the position at rest.
      _game?.skipTurn();
      if (widget.events == null) _applyRest(keepLanding: true);
    }
  }

  @override
  void didUpdateWidget(BoardView old) {
    super.didUpdateWidget(old);
    if (widget.flipForPlayerOne != old.flipForPlayerOne) {
      _game?.flip = widget.flipForPlayerOne;
    }

    if (widget.events != null) {
      // A new list of events is a new turn; a rebuild with the same list is not.
      if (!identical(widget.events, old.events)) _startTurn();
      return;
    }

    final changed = old.events != null ||
        widget.state != old.state ||
        widget.inputEnabled != old.inputEnabled;
    if (changed) {
      // The ring of the landing hole stays when the position did not change, or
      // when the parent moved to the position the turn just ended on.
      final keep = widget.state == old.state ||
          (old.events != null &&
              _sameCounts(widget.state.holes, _holes) &&
              _sameCounts(widget.state.pits, _pits));
      _applyRest(keepLanding: keep);
    }
  }

  // ---------------------------------------------------------------- at rest

  void _applyRest({required bool keepLanding}) {
    final state = widget.state;
    _holes = state.holes;
    _pits = state.pits;
    _tappable = widget.inputEnabled && widget.events == null
        ? legalMoves(state).toSet()
        : <int>{};
    if (!keepLanding) _landing = null;
    // Called from the lifecycle methods, which are followed by a build anyway.
    _pushToGame();
  }

  /// Gives the position at rest to the animated board, if there is one.
  void _pushToGame() {
    final game = _game;
    if (game == null) return;
    game
      ..flip = widget.flipForPlayerOne
      ..showPosition(
        holes: _holes,
        pits: _pits,
        tappable: _tappable,
        landing: _landing,
      );
  }

  /// Like [_pushToGame] and also rebuilds, for changes that arrive later (from
  /// the game, or after a frame) and not from a lifecycle method.
  void _refresh() {
    _pushToGame();
    if (mounted) setState(() {});
  }

  // ------------------------------------------------------------ playing a turn

  void _startTurn() {
    final events = widget.events!;
    _tappable = <int>{};
    if (_reduced) {
      _finishInstantly(events);
      return;
    }
    _ensureGame().playTurn(
      from: widget.state,
      events: events,
      onEventStarted: widget.onEventStarted,
      onDone: () => _turnDone(events),
      onError: (error) => _turnFailed(events, error),
    );
  }

  void _turnDone(List<GameEvent> events) {
    if (!mounted || !identical(widget.events, events)) return;
    final game = _game!;
    _holes = game.holeCounts;
    _pits = game.pitCounts;
    _landing = game.landing;
    _checkAgainstExpected();
    widget.onEventsDone?.call();
  }

  void _turnFailed(List<GameEvent> events, Object error) {
    if (!mounted || !identical(widget.events, events)) return;
    debugPrint('BoardView: the events could not be played: $error');
    _holes = widget.state.holes;
    _pits = widget.state.pits;
    _landing = null;
    _checkAgainstExpected(force: true);
    widget.onEventsDone?.call();
  }

  /// With reduced motion: apply the whole turn at once, and tell the parent
  /// after this frame (a parent cannot be changed while it is being built).
  void _finishInstantly(List<GameEvent> events) {
    final model = BoardModel.fromState(widget.state);
    var failed = false;
    try {
      for (final event in events) {
        model.apply(event);
      }
    } on StateError catch (error) {
      failed = true;
      debugPrint('BoardView: the events could not be applied: $error');
    }
    if (failed) {
      _holes = widget.state.holes;
      _pits = widget.state.pits;
      _landing = null;
    } else {
      _holes = model.holes;
      _pits = model.pits;
      _landing = model.lastSown;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !identical(widget.events, events)) return;
      _checkAgainstExpected(force: failed);
      widget.onEventsDone?.call();
    });
  }

  /// Compares the board with [BoardView.expectedAfter]; on a difference, logs
  /// an error and shows the expected position. [force] snaps even when the
  /// counts happen to match (used after a failure).
  void _checkAgainstExpected({bool force = false}) {
    final expected = widget.expectedAfter;
    if (expected == null) {
      _refresh();
      return;
    }
    final matches = _sameCounts(_holes, expected.holes) &&
        _sameCounts(_pits, expected.pits);
    if (!matches || force) {
      if (!matches) {
        debugPrint(
          'BoardView: the animation ended on holes $_holes pits $_pits but '
          'expectedAfter is holes ${expected.holes} pits ${expected.pits}. '
          'Snapping to expectedAfter.',
        );
      }
      _holes = expected.holes;
      _pits = expected.pits;
    }
    _refresh();
  }

  static bool _sameCounts(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  // -------------------------------------------------------------------- taps

  void _onTapUp(Offset position, Size size) {
    // A tap while a turn plays skips to its end.
    if (widget.events != null) {
      _game?.skipTurn();
      return;
    }
    if (!widget.inputEnabled) return;
    // A little wider than the hole itself: it is a finger, not a mouse.
    final reach = holeRadius(size) * 1.15;
    for (var hole = 0; hole < 12; hole++) {
      final center = holeCenter(hole, size, flip: widget.flipForPlayerOne);
      if ((position - center).distance <= reach) {
        if (_tappable.contains(hole)) widget.onHoleTap(hole);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Center(
      child: AspectRatio(
        aspectRatio: boardAspect,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final size = constraints.biggest;
            return GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapUp: (details) => _onTapUp(details.localPosition, size),
              child: _reduced
                  ? SizedBox.expand(
                      child: CustomPaint(
                        key: const ValueKey('static-board'),
                        painter: StaticBoardPainter(
                          holes: _holes,
                          pits: _pits,
                          tappable: _tappable,
                          landing: _landing,
                          flip: widget.flipForPlayerOne,
                          palette: BoardPalette.darkWood,
                        ),
                      ),
                    )
                  : GameWidget(game: _ensureGame()),
            );
          },
        ),
      ),
    );
  }
}

import 'dart:math' as math;

import 'package:flame/extensions.dart';
import 'package:flame/game.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;

import '../../engine/events.dart';
import '../../engine/game_state.dart';
import 'board_model.dart';
import 'board_palette.dart';
import 'components/board_background_component.dart';
import 'components/hand_component.dart';
import 'components/hole_component.dart';
import 'components/pit_component.dart';
import 'components/seed_component.dart';
import 'layout.dart';
import 'pebbles.dart';
import 'turn_frame.dart';
import 'turn_player.dart';

/// The Flame game that draws the board (U1-04, U1-05): the wooden background,
/// 12 holes and 2 pits, placed by layout.dart.
///
/// It either shows a position at rest ([showPosition]) or plays one turn
/// ([playTurn]): a [TurnPlayer] keeps the time, [frameOf] says what the board
/// looks like at that instant, and this class only draws it.
class BoardGame extends FlameGame {
  BoardGame({BoardPalette palette = BoardPalette.darkWood, bool flip = false})
      : _palette = palette,
        _flip = flip;

  BoardPalette _palette;
  bool _flip;

  List<int> _holeCounts = List<int>.filled(12, 0);
  List<int> _pitCounts = [0, 0];
  Set<int> _tappable = <int>{};
  int? _landing;

  final BoardBackgroundComponent _background = BoardBackgroundComponent(
    palette: BoardPalette.darkWood,
  );
  final List<HoleComponent> _holes = [];
  final List<PitComponent> _pits = [];
  final List<SeedComponent> _seeds = [];
  final HandComponent _hand = HandComponent(
    palette: BoardPalette.darkWood,
    priority: 4,
  );

  Size _boardSize = Size.zero;
  double _holeRadius = 0;
  bool _ready = false;

  // Idle pause (NFR-10): when nothing animates the game loop is stopped, so the
  // board costs no CPU. Any change to the board wakes it up again.
  int _idleFrames = 0;
  bool _idlePaused = false;
  bool _inBackground = false;
  bool _pulseGlow = true;

  /// When false, a board that only waits for a tap stops its game loop like an
  /// idle board, so the glow stays still. Widget tests turn it off so that
  /// pumpAndSettle() can finish. The app keeps the default (true).
  bool get pulseGlow => _pulseGlow;
  set pulseGlow(bool value) {
    _pulseGlow = value;
    _wake();
  }

  // The turn being played, if any.
  TurnPlayer? _player;
  void Function()? _onTurnDone;
  void Function(Object error)? _onTurnError;
  void Function()? _queuedTurn;

  /// True once the components exist and are placed.
  bool get isReady => _ready;

  /// True while a turn is being played.
  bool get isPlaying => _player != null;

  /// The hole where the last seed landed in the turn that just ended (it has
  /// the dashed ring), or the one given to [showPosition].
  int? get landing => _landing;

  /// The seeds in the 12 holes and in the 2 pits as the board holds them at
  /// rest (after a turn ends, the final position).
  List<int> get holeCounts => List.unmodifiable(_holeCounts);
  List<int> get pitCounts => List.unmodifiable(_pitCounts);

  /// The 12 hole components, by hole number (empty until [isReady]).
  List<HoleComponent> get holeComponents => List.unmodifiable(_holes);

  /// The 2 pit components, by player (empty until [isReady]).
  List<PitComponent> get pitComponents => List.unmodifiable(_pits);

  /// The pebbles in the air (empty until [isReady]).
  List<SeedComponent> get seedComponents => List.unmodifiable(_seeds);

  /// The count pill of the hand.
  HandComponent get handComponent => _hand;

  /// How many seeds are drawn in the air right now.
  int get flyingSeedCount => _seeds.where((s) => s.visible).length;

  BoardPalette get palette => _palette;
  set palette(BoardPalette value) {
    _palette = value;
    if (_ready) _applyState();
    _wake();
  }

  /// Rotate the board by 180 degrees (two-player mode, player 1 to move).
  set flip(bool value) {
    _flip = value;
    if (_ready) _applyLayout();
    _wake();
  }

  /// The board is drawn over whatever is behind the game.
  @override
  Color backgroundColor() => const Color(0x00000000);

  @override
  Future<void> onLoad() async {
    for (var h = 0; h < 12; h++) {
      _holes.add(HoleComponent(hole: h, palette: _palette, priority: 2));
    }
    for (var p = 0; p < 2; p++) {
      _pits.add(PitComponent(player: p, palette: _palette, priority: 1));
    }
    // One sown seed or up to six captured seeds are in the air at a time.
    for (var i = 0; i < maxCaptureSeeds; i++) {
      _seeds.add(
        SeedComponent(palette: _palette, priority: 3)..tilt = 0.4 + 0.7 * i,
      );
    }
    _background.priority = 0;
    await addAll([_background, ..._pits, ..._holes, ..._seeds, _hand]);
    _ready = true;
    _applyState();
    _applyLayout();
    final queued = _queuedTurn;
    _queuedTurn = null;
    queued?.call();
  }

  @override
  void onGameResize(Vector2 size) {
    super.onGameResize(size);
    _boardSize = Size(size.x, size.y);
    if (_ready) _applyLayout();
    _wake();
  }

  @override
  void update(double dt) {
    _advance(dt);
    super.update(dt);
    _pauseWhenIdle();
  }

  /// True when nothing on the board moves: it is loaded, no turn is playing
  /// and no hole pulses. The dashed landing ring is drawn still.
  bool get isIdle =>
      _ready && _player == null && (_tappable.isEmpty || !_pulseGlow);

  /// True while the game loop is stopped because the board is idle (not
  /// because the app is in the background).
  bool get isIdlePaused => _idlePaused;

  /// Stops the game loop once the board has been idle for two frames, so the
  /// last change is drawn before it stops.
  void _pauseWhenIdle() {
    if (!isIdle) {
      _idleFrames = 0;
      return;
    }
    _idleFrames++;
    if (_idleFrames >= 2 && !paused) {
      pauseEngine();
      _idlePaused = true;
    }
  }

  /// Starts the game loop again after an idle pause. Called whenever the board
  /// changes. It does nothing while the app is in the background.
  void _wake() {
    _idleFrames = 0;
    if (_idlePaused && !_inBackground) {
      _idlePaused = false;
      resumeEngine();
    }
  }

  @override
  void lifecycleStateChange(AppLifecycleState state) {
    super.lifecycleStateChange(state);
    _inBackground = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    if (!_inBackground) _wake();
  }

  /// Shows a position at rest: the seeds in the [holes] (12) and [pits] (2),
  /// a ring on each of the [tappable] holes, and a dashed ring on the [landing]
  /// hole. It replaces any turn that is being played.
  void showPosition({
    required List<int> holes,
    required List<int> pits,
    Set<int> tappable = const <int>{},
    int? landing,
  }) {
    assert(holes.length == 12 && pits.length == 2);
    _player = null;
    _onTurnDone = null;
    _onTurnError = null;
    _holeCounts = List<int>.of(holes);
    _pitCounts = List<int>.of(pits);
    _tappable = Set<int>.of(tappable);
    _landing = landing;
    if (_ready) {
      _hideEffects();
      _applyState();
    }
    _wake();
  }

  /// Plays the [events] of one turn, starting from the position [from]
  /// (the board shows it from the first frame).
  ///
  /// [onEventStarted] is called as each event begins (the sound listens to it),
  /// [onDone] once after the last event, and [onError] instead of [onDone] if
  /// an event cannot happen on the board (the caller should then show the true
  /// position with [showPosition]). [durationScale] is the animation speed:
  /// 1 normal, 1.6 slow, 0.6 fast. A turn that is already playing is dropped.
  void playTurn({
    required GameState from,
    required List<GameEvent> events,
    double durationScale = 1.0,
    void Function(GameEvent event)? onEventStarted,
    void Function()? onDone,
    void Function(Object error)? onError,
  }) {
    if (!_ready) {
      // Before the components exist: start as soon as they do.
      _queuedTurn = () => playTurn(
            from: from,
            events: events,
            durationScale: durationScale,
            onEventStarted: onEventStarted,
            onDone: onDone,
            onError: onError,
          );
      return;
    }
    _wake();
    _player = TurnPlayer(
      model: BoardModel.fromState(from),
      events: events,
      durationScale: durationScale,
      onEventStarted: onEventStarted,
    );
    _onTurnDone = onDone;
    _onTurnError = onError;
    _tappable = <int>{};
    _landing = null;
    _advance(0); // announces the first event, and shows the first frame
  }

  /// Finishes the turn at once: the board jumps to the final position and
  /// [onDone] is called. Does nothing when no turn is playing.
  void skipTurn() {
    final player = _player;
    if (player == null) return;
    try {
      player.skip();
    } on StateError catch (error) {
      _failTurn(error);
      return;
    }
    _finishTurn();
  }

  void _advance(double dt) {
    final player = _player;
    if (player == null) return;
    try {
      player.update(dt);
    } on StateError catch (error) {
      _failTurn(error);
      return;
    }
    if (player.isDone) {
      _finishTurn();
    } else {
      _showFrame(player);
    }
  }

  void _finishTurn() {
    final player = _player;
    if (player == null) return;
    final model = player.model;
    _holeCounts = List<int>.of(model.holes);
    _pitCounts = List<int>.of(model.pits);
    _landing = model.lastSown;
    _tappable = <int>{};
    _player = null;
    _onTurnError = null;
    final done = _onTurnDone;
    _onTurnDone = null;
    _hideEffects();
    _applyState();
    done?.call();
  }

  void _failTurn(Object error) {
    final onError = _onTurnError;
    _player = null;
    _onTurnDone = null;
    _onTurnError = null;
    _hideEffects();
    onError?.call(error);
  }

  void _hideEffects() {
    for (final seed in _seeds) {
      seed.visible = false;
    }
    _hand.visible = false;
  }

  /// Draws one instant of the turn.
  void _showFrame(TurnPlayer player) {
    final frame = frameOf(player);
    for (final hole in _holes) {
      hole
        ..palette = _palette
        ..count = frame.holes[hole.hole]
        ..tappable = frame.selected == hole.hole
        ..landing = false;
    }
    for (final pit in _pits) {
      pit.count = frame.pits[pit.player];
    }

    for (var i = 0; i < _seeds.length; i++) {
      if (i < frame.seeds.length) {
        _placeSeed(_seeds[i], frame.seeds[i]);
      } else {
        _seeds[i].visible = false;
      }
    }

    // The hand count follows the sown seed, or waits at the lifted hole.
    Vector2? handPlace;
    if (frame.seeds.isNotEmpty && frame.hand > 0) {
      handPlace = _seeds.first.position;
    } else if (frame.handAt != null && frame.hand > 0) {
      handPlace = _centerOf(frame.handAt!);
    }
    if (handPlace == null) {
      _hand.visible = false;
    } else {
      _hand
        ..visible = true
        ..count = frame.hand
        ..position = handPlace + Vector2(0, -_holeRadius * 1.15);
    }
  }

  Vector2 _centerOf(Place place) => isPit(place)
      ? _pits[place - 12].position.clone()
      : _holes[place].position.clone();

  void _placeSeed(SeedComponent seed, FlyingSeed flying) {
    final from = _centerOf(flying.from);
    final to = _centerOf(flying.to);
    // Ease in and out, and rise in a small arc, like a seed thrown.
    final t = flying.t * flying.t * (3 - 2 * flying.t);
    final arc = math.sin(math.pi * flying.t) * _holeRadius * 0.7;
    final sideways = (flying.lane % 3 - 1) * _holeRadius * 0.22;
    seed
      ..visible = true
      ..palette = _palette
      ..shade = flying.shade
      ..size = Vector2.all(_holeRadius * pebbleRadius * 2.3)
      ..position = from + (to - from) * t + Vector2(sideways, -arc);
  }

  void _applyState() {
    _background.palette = _palette;
    _hand.palette = _palette;
    for (final hole in _holes) {
      hole
        ..palette = _palette
        ..count = _holeCounts[hole.hole]
        ..tappable = _tappable.contains(hole.hole)
        ..landing = _landing == hole.hole;
    }
    for (final pit in _pits) {
      pit
        ..palette = _palette
        ..count = _pitCounts[pit.player];
    }
    for (final seed in _seeds) {
      seed.palette = _palette;
    }
  }

  void _applyLayout() {
    final board = _boardSize;
    if (board.isEmpty) return;
    _background
      ..position = Vector2.zero()
      ..size = Vector2(board.width, board.height);

    _holeRadius = holeRadius(board);
    final diameter = _holeRadius * 2;
    for (final hole in _holes) {
      final center = holeCenter(hole.hole, board, flip: _flip);
      hole
        ..position = Vector2(center.dx, center.dy)
        ..size = Vector2.all(diameter)
        // The pill goes on the outside: above the top row, below the bottom.
        ..pillAbove = center.dy < board.height / 2;
    }

    final pit = pitSize(board);
    for (final component in _pits) {
      final center = pitCenter(component.player, board, flip: _flip);
      component
        ..position = Vector2(center.dx, center.dy)
        ..size = Vector2(pit.width, pit.height);
    }
    _hand.size = Vector2.all(diameter);
  }
}

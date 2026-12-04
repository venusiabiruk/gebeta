import 'dart:math' as math;

import '../../engine/events.dart';
import 'pebbles.dart';
import 'turn_player.dart';

// What the board shows at one instant of a turn (U1-05). A pure function of the
// TurnPlayer, with no Flame or Flutter import, so it is unit tested without a
// screen. The Flame board only draws what a TurnFrame says.
//
// The rule that makes the animation trustworthy: seeds are never created or
// lost on screen. At every instant,
//   seeds in the holes + seeds in the pits + seeds in the hand = the total.

/// Where a flying seed starts or ends: a hole (0 to 11) or a pit ([pitPlace]).
typedef Place = int;

/// The place of the capture pit of [player]: 12 for player 0, 13 for player 1.
Place pitPlace(int player) => 12 + player;

/// True when [place] is a pit and not a hole.
bool isPit(Place place) => place >= 12;

/// One seed on its way from [from] to [to]. [t] is how far it has gone, from 0
/// to 1. A sown seed can be at exactly 0 or 1 for a frame (just leaving, just
/// landing); the seeds of a capture are only listed while strictly in between.
class FlyingSeed {
  const FlyingSeed({
    required this.from,
    required this.to,
    required this.t,
    required this.shade,
    this.lane = 0,
  });

  final Place from;
  final Place to;
  final double t;

  /// Which pebble color to draw, 0 to [pebbleShades] - 1.
  final int shade;

  /// 0 for a sown seed; 0, 1, 2... for the seeds of a capture, so that they do
  /// not all fly along exactly the same line.
  final int lane;
}

/// The picture at one instant.
class TurnFrame {
  const TurnFrame({
    required this.holes,
    required this.pits,
    required this.hand,
    required this.handAt,
    required this.selected,
    required this.seeds,
  });

  /// Seeds to show in holes 0 to 11 and in the two pits.
  final List<int> holes;
  final List<int> pits;

  /// Seeds in the hand: lifted and not yet landed (the one in flight included).
  final int hand;

  /// The hole the hand is at (the hole of the last lift or sow), or null when
  /// the hand is empty or has not moved yet.
  final Place? handAt;

  /// The hole being lifted right now: it gets the pulsing ring.
  final int? selected;

  /// The seeds in the air.
  final List<FlyingSeed> seeds;

  /// Seeds in holes, pits and hand together: the same at every instant.
  int get total =>
      holes.fold<int>(0, (a, b) => a + b) +
      pits.fold<int>(0, (a, b) => a + b) +
      hand;
}

/// At most this many seeds fly in a capture, however many are captured.
const int maxCaptureSeeds = 6;

/// The frame for the turn player's current instant.
TurnFrame frameOf(TurnPlayer player) {
  final model = player.model;
  final holes = List<int>.of(model.holes);
  final pits = List<int>.of(model.pits);
  var hand = model.hand;
  Place? handAt;
  int? selected;
  final seeds = <FlyingSeed>[];

  final event = player.current;
  final progress = player.progress;
  final previous =
      player.finishedCount > 0 ? player.events[player.finishedCount - 1] : null;
  // Where the hand is: at the hole of the latest Lift or Sow.
  final handHole = previous is LiftEvent
      ? previous.hole
      : previous is SowEvent
          ? previous.hole
          : null;

  switch (event) {
    case LiftEvent():
      selected = event.hole;
      // The seeds leave the hole for the hand one after the other.
      final moved = (progress * event.seeds).floor();
      holes[event.hole] -= moved;
      hand += moved;
      handAt = moved > 0 ? event.hole : null;
    case SowEvent():
      handAt = handHole;
      if (handHole != null) {
        seeds.add(
          FlyingSeed(
            from: handHole,
            to: event.hole,
            t: progress,
            shade: player.finishedCount % pebbleShades,
          ),
        );
      }
    case CaptureEvent():
      final moved = (progress * event.seeds).floor();
      holes[event.hole] -= moved;
      pits[model.mover] += moved;
      // Up to six seeds fly one after the other, each taking half the time.
      final flying = math.min(event.seeds, maxCaptureSeeds);
      for (var i = 0; i < flying; i++) {
        final start = 0.5 * i / flying;
        final t = (progress - start) / 0.5;
        if (t > 0 && t < 1) {
          seeds.add(
            FlyingSeed(
              from: event.hole,
              to: pitPlace(model.mover),
              t: t,
              shade: i % pebbleShades,
              lane: i,
            ),
          );
        }
      }
    case TurnEndEvent():
    case null:
      break;
  }

  return TurnFrame(
    holes: holes,
    pits: pits,
    hand: hand,
    handAt: handAt,
    selected: selected,
    seeds: seeds,
  );
}

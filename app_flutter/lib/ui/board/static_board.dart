import 'package:flutter/rendering.dart';

import 'board_painter.dart';
import 'board_palette.dart';
import 'layout.dart';

/// The board drawn once, with no animation at all (U1-05). BoardView uses it
/// when the person asks the phone for reduced motion, and it does not need a
/// running game loop, so widget tests can wait for the screen to settle.
///
/// It draws exactly what BoardGame draws for a position at rest, except that the
/// rings of the legal holes do not pulse.
class StaticBoardPainter extends CustomPainter {
  const StaticBoardPainter({
    required this.holes,
    required this.pits,
    required this.tappable,
    required this.landing,
    required this.flip,
    required this.palette,
  });

  final List<int> holes;
  final List<int> pits;
  final Set<int> tappable;
  final int? landing;
  final bool flip;
  final BoardPalette palette;

  @override
  void paint(Canvas canvas, Size size) {
    paintBoardBackground(canvas, size, palette);

    final pit = pitSize(size);
    for (var player = 0; player < 2; player++) {
      paintPit(
        canvas,
        Rect.fromCenter(
          center: pitCenter(player, size, flip: flip),
          width: pit.width,
          height: pit.height,
        ),
        palette,
        count: pits[player],
        seed: 100 + player,
      );
    }

    final radius = holeRadius(size);
    for (var hole = 0; hole < 12; hole++) {
      final center = holeCenter(hole, size, flip: flip);
      paintHole(
        canvas,
        center,
        radius,
        palette,
        count: holes[hole],
        seed: hole,
        tappable: tappable.contains(hole),
        landing: landing == hole,
        pulse: 0.5,
      );
      paintHolePill(
        canvas,
        center,
        radius,
        holes[hole],
        palette,
        above: center.dy < size.height / 2,
      );
    }
  }

  @override
  bool shouldRepaint(StaticBoardPainter old) =>
      old.holes != holes ||
      old.pits != pits ||
      old.tappable != tappable ||
      old.landing != landing ||
      old.flip != flip ||
      old.palette != palette;
}
